extends Control
## Greybox of the map screen (design/ux/hud.md, approved 2026-11-22; slice 2 adds the map bubbles): the continent map
## with the HUD zones in Godot's default look. Z1 top bar, Z2 window buttons, Z3 portrait cluster, Z4 map modes and
## zoom, Z5 the season turn, Z6 one panel, Z7 the summary, the event card and the focus comparison; on the map, your
## bubble, the abode bubble and, at region zoom, the area bubbles. It plays the real game through the session's existing commands; it
## never changes game state itself.
##
## Launch (windowed, by scene path; run/main_scene stays unset):
##   Godot_v4.7.1-stable_win64.exe --path . --windowed --resolution 1280x720 res://src/ui/greybox/map_screen.tscn
##       [-- --seed N] [--demo --shot-dir res://production/qa/evidence/hud-greybox]
## [--ratings-off] switches Power Rankings' fights off for the run (the demo uses it).
## --demo plays a fixed script (sheet, seasons, events, a journey, region zoom and bubbles) and saves a screenshot at each step to
## --shot-dir, then quits: the run-and-observe evidence (.claude/docs/run-and-observe.md).
##
## Greybox limits (stated on screen): the LLM is off.

## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null
var _llm: LlmService = null
var _a11y_live_region: Label = null
var _last_announced_locale: String = ""
var _last_locale_switch_ms: float = 0.0

## Returns the active dependency-injected [Loc] runtime owned by this screen.
func loc_service() -> Loc:
	return _loc()

## Returns the hidden Godot 4.7.1 AccessKit [constant AccessibilityServer.LIVE_POLITE] live region.
func a11y_live_region() -> Label:
	return _a11y_live_region

## Returns the active session's [LlmService] (language synced on boot and on live locale switch).
func llm_service() -> LlmService:
	return _llm

## Duration in milliseconds of the most recent live locale switch ([method _on_locale_changed]).
func last_locale_switch_ms() -> float:
	return _last_locale_switch_ms

## Returns the Presentation-layer [AudioManager] facade owned by this screen.
func audio_manager() -> AudioManager:
	return _audio

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	return _loc().t(key, params, ctx)

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

func _exit_tree() -> void:
	if loc != null and HudReadouts.active_loc() == loc:
		HudReadouts.set_active_loc(null)

const UI_FILE := "ui_hud"
const _QuestsWindow := preload("res://src/ui/windows/quests_window.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _NewsWindow := preload("res://src/ui/windows/news_window.gd")
const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")
const _BeastsWindowScene := preload("res://src/ui/windows/beasts_window.tscn")
const _CompanionMaterialPicker := preload("res://src/ui/windows/companion_material_picker.gd")
const _PerkPickerOverlay := preload("res://src/ui/windows/perk_picker_overlay.gd")
const _WayGlimpseModal := preload("res://src/ui/dao_do/way_glimpse_modal.gd")
const _AlertRow := preload("res://src/ui/hud/alert_row.gd")
const _OnboardingHintBanner := preload("res://src/ui/hud/onboarding_hint_banner.gd")

var gd: GameData
var session: GameSession
var turn: TurnController
var _cfg: Dictionary = {}
var _job := BackgroundCall.new()
var _job_kind: String = ""
var _last_turn_msec: int = -100000
var _args: PackedStringArray = []

var _map := MapView.new()
var _loading := ColorRect.new()
var _loading_label := Label.new()
const BAR_TOP := 16.0                 # Z1's top edge: edge_margin (hud.md Layout Zones, safe zone)
var _bar_h: float = 56.0              # top_bar_height (ui_hud.json; applied by _apply_topbar)
var _z1 := Control.new()
var _z1_boxes := HBoxContainer.new()
var _strip := TextureRect.new()       # the carved strip, tiled sideways (art bible 7.13)
var _dividers: Array[TextureRect] = []
var _sect_divider: TextureRect = null # hidden with the contextual sect box
var _cartouche := TextureRect.new()   # element 3's frame
var _season_icon := TextureRect.new()
var _season_tex: Dictionary = {}      # season index -> its medallion
var _alert_row := _AlertRow.new()
var _hint_banner := _OnboardingHintBanner.new()
var _reminder_pip := PanelContainer.new()
var _reminder_pip_lbl := Label.new()
var _z3 := PanelContainer.new()
var _z4 := HBoxContainer.new()
var _z5 := PanelContainer.new()
var _mode_buttons: Dictionary = {}    # map mode key ("", "development", "goods") -> Button
var _active_map_mode: String = ""
var _mode_legend := PanelContainer.new()
# Z1 resource boxes (design/ux/hud.md elements 2, 8, 10, 33-35; CJK/geometric fallbacks stand in when painted icons absent)
var _stones := ResourceBox.new("Linh thạch", "◆")
var _box_life := ResourceBox.new("Lifespan", "壽")
var _box_cult := ResourceBox.new("Cultivation", "道", 288.0, true)
var _box_power := ResourceBox.new("Rating", "武")
var _box_renown := ResourceBox.new("Renown", "名")
var _box_sect := ResourceBox.new("Sect contribution", "宗")
var _seen_index: int = -1        # the season the last refresh saw
var _season_shot: int = -1       # --season=N in shots: the season whose snow the map shows (-1 = the clock's)
var _seen_player: String = ""    # a new life (succession) clears the baseline
var _seen_values: Dictionary = {}
var _baseline: Dictionary = {}   # each box's change from the last resolution (hud.md Resource box: the change)
var _season := Label.new()
var _focus := Button.new()
var _zoom_button := Button.new()
var _comparison := FocusComparison.new()
var _zones: Array = []   # Z1-Z5 controls: bubbles are hidden under them
var _trip_key: String = ""
var _trip_cache: Array = []
var _end_turn := Button.new()
var _turn_note := Label.new()
var _sheet_button := Button.new()
var _portrait := Button.new()
var _hud_portrait_src: Texture2D = null
var _panel := TextPanel.new()
var _province := ProvinceWindow.new()   # the province window in the host (design/ux/province-panel.md, draft)
var _fight := FightScreen.new()
var _people_list := VBoxContainer.new()
var _places := PlacesPanel.new()
var _places_button: Button = null
var _win := WindowHost.new()            # Z6 windows (src/ui/windows/; ui_windows.json): character sheet, ...
var _wcfg: Dictionary = {}              # ui_windows.json
var _win_buttons: Dictionary = {}       # window kind -> its Z2 button
var _win_btn_meta: Dictionary = {}      # window kind -> {label, key, built, badge}
var _z2_box: GridContainer = null
var _outliner_plate: PanelContainer = null
var _rail_compact: bool = false
var _win_action: String = ""            # the window action whose job runs
var _win_args: Array = []
var _last_action_line: String = ""      # the last window action's first answer line (the actions smoke)
var _menu := GameMenu.new()             # design/ux/game-menu.md
var _audio := AudioManager.new()        # System #38 Audio (src/ui/audio/, ADR-0006)
var _full := FullScreenHost.new()       # full screens (hud.md Layout Zones): the abode, Đạo Đồ, tribulation, succession
var _dao_do_screen := DaoDoScreen.new()  # design/ux/dao-do-view.md
var _tribulation_screen := TribulationScreen.new()   # design/gdd/thien-kiep.md (AC-TK-80..83)
var _succession_screen := SuccessionScreen.new()     # design/gdd/codex-karmic-carryover.md (AC-CK-18)
var _refining_screen := _RefiningWindow.new()         # design/ux/refining-window.md (AC-AR-17)
var _talisman_screen := _TalismanScreen.new()         # design/ux/talisman-screen.md (m1-tl-007)
var _sealing_strip := VBoxContainer.new()             # Z5 active Phù Bảo sealing progress strip
var _sealing_label := Label.new()
var _sealing_bar := ProgressBar.new()
var _sealing_stop_btn := Button.new()
var _sealing_step_btn := Button.new()
var _sealing_inspect_btn := Button.new()
var _sealing_cancel_btn := Button.new()
var _sealing_cancel_armed: bool = false
var _multi_strip := VBoxContainer.new()               # Z5 stepped multi-season strip (ClosedDoor / RetreatUntilRipe)
var _multi_label := Label.new()
var _multi_bar := ProgressBar.new()
var _multi_stop_btn := Button.new()
var _multi_step_btn := Button.new()
var _multi_end_btn := Button.new()
var _multi_active: bool = false
var _multi_kind: String = ""
var _multi_elapsed: int = 0
var _multi_planned: int = 0
var _multi_paused: bool = false
var _multi_stop_latched: bool = false
var _multi_stop_reason: String = ""
var _multi_digest_lines: Array = []
var _abode_screen: AbodeScreen = null
var _snoozed_alert_ids: Dictionary = {}               # alert_id -> true (cleared on season advance / new life)
var _muted_alert_kinds: Dictionary = {}               # kind -> true (synced with GameMenu Notification Settings)
var _ignored_alert_seasons: Dictionary = {}           # alert_id -> seasons unacknowledged while still active
var _last_alerts: Array = []                          # latest sorted Advisor.alerts(session)
var _hint_shown_keys: Dictionary = {}                 # "season:screen_open_id:hint_id" -> true (rate-limit)
var _screen_open_id: int = 0                          # increments on window/full-screen open (not locale rebuild)
var _tooltip_opened_once: bool = false
var _tooltip_locked_once: bool = false
var _pre_action_snap: Dictionary = {}                 # snapshot before 0-season window action (for action toasts)
var _pre_action_season_idx: int = -1
var _event_preview_override: Dictionary = {}          # temporary Foreseen Event Card prep override
var _event_preview_choice: int = -1
var _event_preview_token: int = 0
var _event_preview_active_token: int = 0
var _current_event_view: Dictionary = {}
var _current_event_odds: Array = []
var _beasts_win: GameWindow = null                    # design/ux/beasts-window.md (m1-sb-009, hotkey B)
var _mat_picker: Control = _CompanionMaterialPicker.new()   # Z7 multi-item material picker (advance_beast / evolve_swarm)
var _perk_picker: PerkPickerOverlay = _PerkPickerOverlay.new()   # Z7 Birth / Succession Destiny Perk picker (m2-pe-006)
var _way_glimpse_modal: WayGlimpseModal = _WayGlimpseModal.new() # Z7 The Way (Đạo) glimpse modal (m3-way-004)
var _z7_modal_holder: CenterContainer = null          # Z7 Natal / Tame decision window container over _dim
var _z7_modal_opener: Control = null
var _codex_store: CodexStore = null      # profile-level Thiên Thư store (user://codex.json in play, "" in test runs)
var _achievement_store: AchievementStore = null  # profile-level Thành Tựu store (user://achievements.json in play, "" in test runs)
var _toast_stack := ToastStack.new()     # bottom-centre HUD toast stack above Z4 (hud.md:263, 731, 747)
const GP_BANNER_SECONDS := 4.5           # hud.md gp_banner_seconds (4.5 s, hover-pausable, non-blocking)
var _gp_banner := PanelContainer.new()   # non-blocking Great Project news banner above Z4 (AC-HUD-GP-05)
var _gp_banner_glyph := Label.new()
var _gp_banner_label := Label.new()
var _gp_banner_jump := Button.new()
var _gp_banner_close := Button.new()
var _gp_banner_active: Dictionary = {}
var _gp_banner_queue: Array[Dictionary] = []
var _gp_banner_elapsed: float = 0.0
var _gp_banner_hovered: bool = false
var _gp_session_alerts: Array[Dictionary] = []
var _gp_prev_by_place: Dictionary = {}
var _gp_seen_event_ids: Dictionary = {}
var _season_gp_events: Array[Dictionary] = []
var _last_gp_sfx_cues: Array[String] = []
var _gp_map_overlay_cache: Array = []
var _season_earned_achievements: Array[Dictionary] = []   # echoed in Season Summary "This season" (hud.md:733)
var _pending_bt_args: Array = []         # breakthrough args forwarded into TribulationScreen confirmation
var _return_to_tribulation: bool = false # Watch Fight returns focus to TribulationScreen on close
var _tree_queue: Array = []              # the plan's marks still to open (one tree_allocate job each)
var _tree_lines: Array = []
var _tree_mastery_queue: Dictionary = {} # staged masteries to commit after _tree_queue completes
var _menu_dim := ColorRect.new()
var _settings: PlayerSettings = null    # user://settings.cfg (none in test runs)
var _save_target: Dictionary = {}       # {name, slot} of the save whose job runs
var _quit_after_save: bool = false
var _quit_mode: String = ""              # "" | "save_and_quit" | "autosave_and_quit"
var _autosave_last_index: int = 0        # last ring slot 1..K used by rolling autosave
var _autosave_seasons_since: int = 0     # completed turns since last rolling autosave
var _shutdown_jobs: Array[BackgroundCall] = []   # off-thread old.shutdown() workers reaped in _process() & on close
var _focus_baselines: Dictionary = {}    # ADR-0007 Phase C UI-only focus risk baselines
var _once_per_bottleneck: bool = false   # ADR-0007 Phase C once-per-bottleneck stop flag
var _once_per_lifespan: bool = false     # ADR-0007 Phase C <=10% lifespan warning ack flag
var _fatal_error_panel: Control = null   # unthemed startup data-error screen (ADR-0012)
var _profile_notice_panel: PanelContainer = null # non-auto-dismissing quarantine alert (ADR-0011)
var _profile_notices_shown: Array[String] = []   # notices drained from CodexStore / AchievementStore at startup
var _menu_button: Button = null
var _borders_button := Button.new()
var _names_button := Button.new()
var _mode_btn_raw: Dictionary = {}    # mode key -> canonical mode name for locale sync
var _outliner := OutlinerPanel.new()     # design/ux/outliner.md (Z2, under the window buttons)
var _pins: OutlinerPins = null
var _tips := TooltipLayer.new()
var _tips_canvas: CanvasLayer = null
var _market_win: MarketWindow = null
var _barter_win: BarterWindow = null
var _economy_win: EconomyWindow = null
var _auction_screen: AuctionHouse = null
var _barter_appraisal_token: int = 0
var _barter_appraisal_active_token: int = 0
var _barter_appraisal_npc: String = ""
var _barter_pending_history_refresh: bool = false
var _centre := CentreWindow.new()
var _dim := ColorRect.new()
var _summary_pending_event: bool = false
var _shots: int = 0
## The UI scale setting in percent (design/ux/hud.md Scaling rule; 75-150 %). The settings menu is not in the greybox, so
## --ui-scale=N sets it for the run.
var _ui_scale_pct: int = 100
var _region_font: Font = null
var _regions_set: bool = false
var _scaling := false
var _world_start_msec: int = 0
var _known_cache: Array = []
var _talk_target: String = ""
var _fight_person: String = ""          # the person whose sheet stepped aside for a practice fight
var _person_after_fight: bool = true   # GameQuery.known_places of the last refresh


func _ready() -> void:
	if _args.is_empty():
		_args = OS.get_cmdline_user_args()
	# Fullscreen when played (user 2026-11-24: "let's just do fullscreen always"). Not in the project file: there it
	# overrode the screenshot and demo runs' --windowed --resolution and put them fullscreen on the user's screen.
	var shot_or_demo: bool = _is_test_run()
	if not shot_or_demo and not OS.get_cmdline_args().has("--windowed"):
		get_window().mode = Window.MODE_FULLSCREEN
	_ui_scale_pct = int(_arg_value("--ui-scale", "100"))
	_apply_scale()
	get_window().size_changed.connect(_apply_scale)
	_build_layout()
	_show_loading(_t("ui.map.generating_the_world"))
	var data_dir: String = _arg_value("--data-dir", "res://assets/data")
	if gd == null:
		gd = GameData.load_from(data_dir)
	var auto_quit_on_err: bool = _is_test_run() or DisplayServer.get_name() == "headless" or _args.has("--quit-on-error")
	if _handle_startup_data_errors(gd, auto_quit_on_err):
		return
	_cfg = gd.file(UI_FILE)
	_alert_row.configure(_cfg)
	_setup_windows()
	_tips.configure(_cfg.get("tooltips", {}))
	var fight_cfg_v: Variant = _cfg.get("fight_screen", {})
	var fight_cfg: Dictionary = (fight_cfg_v as Dictionary).duplicate() if fight_cfg_v is Dictionary else {}
	fight_cfg["engine_rules"] = GameQuery.combat_engine_rules(gd)
	_fight.configure(fight_cfg)
	# the Rosewood theme (art bible 7.10-7.12): wood for the HUD, parchment for the windows, tooltips and the fight
	var tcfg: Dictionary = _cfg.get("theme", {})
	var paper: Dictionary = RosewoodTheme.build(tcfg, {}, "paper")
	var wood: Dictionary = RosewoodTheme.build(tcfg, {}, "wood")
	for e in paper.errors:
		push_warning("theme: " + str(e))
	theme = wood.theme
	for w in [_panel, _places, _centre, _comparison, _win, _menu, _mat_picker, _perk_picker, _way_glimpse_modal]:
		(w as Control).theme = paper.theme
		(w as Control).theme_type_variation = &"WindowPanel"
	if _z7_modal_holder != null:
		_z7_modal_holder.theme = paper.theme
	_tips.theme = paper.theme
	_full.theme = paper.theme   # a board under the top bar with a parchment column (its own variations)
	_region_font = paper.fonts.heading
	_fight.apply_theme(paper.theme, str(tcfg.get("wood_texture", "")), str(_cfg.get("topbar", {}).get("strip", "")))
	LinkStyle.set_fonts(paper.fonts.strong, paper.fonts.italics)
	LinkStyle.configure(_cfg.get("link_styles", {}))
	_apply_topbar(paper.fonts.strong)
	# The date cartouche carries a tooltip on hover; keep warm gold lettering without a cluttering underline.
	_season.add_theme_color_override("font_color", Color("#E8C268"))
	_style_z5_end_turn()
	_layout_right_rail.call_deferred()
	_layout_bottom_toolbar.call_deferred()
	_tips.chain.resolve = func(key: String) -> Dictionary: return TooltipLayer.term_content(gd.file("ui_terms").get("terms", {}), key)
	if session != null:
		if _codex_store == null:
			_codex_store = CodexStore.new(_codex_path())
		if _achievement_store == null:
			_achievement_store = AchievementStore.new(_achievements_path())
		_drain_profile_notices()
		turn = TurnController.new(session)
		turn.loc = _loc()
		_loading.visible = false
		_refresh()
		_audio.set_ambience("map_default")
		_sync_music_context()
		return
	# Power Rankings runs (rule 13 one season late and worker processes, 2026-11-22); --ratings-off switches its fights
	# off for this run. Test runs (--demo, --shot-and-quit) default to off, since they press through seasons with no
	# pause and would wait 40-50 s for every batch (measured 2026-11-23); --ratings-on keeps them on.
	if _ratings_off():
		var rankings: Dictionary = gd.file("combat_rankings")
		if rankings.has("enabled"):
			rankings["enabled"] = false
	# ADR-0012 §5: apply all pre-session overrides strictly before gd.freeze() and session handoff.
	gd.freeze()
	var seed_v: int = int(_arg_value("--seed", str(_greybox().get("seed", 7))))
	_codex_store = CodexStore.new(_codex_path())
	_achievement_store = AchievementStore.new(_achievements_path())
	_drain_profile_notices()
	_job_kind = "new_game"
	_world_start_msec = Time.get_ticks_msec()
	_job.start(_new_game.bind(seed_v))
	if _args.has("--demo"):
		_run_demo.call_deferred()


## Fail-fast startup guard (ADR-0012 §3.4 / AC-DC-13): checks `data.registry.errors` before theme
## building or worldgen, shows an unthemed fatal error panel, logs to stderr, and quits non-zero
## in automated/headless modes. Returns true when startup must halt.
func _handle_startup_data_errors(data: GameData, auto_quit: bool = false) -> bool:
	var errs: PackedStringArray = PackedStringArray()
	if data == null or data.registry == null:
		errs.append("GameData registry failed to initialize.")
	else:
		errs = data.registry.errors
	if errs.is_empty():
		return false
	_loading.visible = false
	session = null
	_job_kind = ""
	for e in errs:
		printerr("FATAL DATA ERROR: " + str(e))
	_show_fatal_data_error(errs)
	if auto_quit and is_inside_tree():
		get_tree().quit(1)
	return true


## Displays an unthemed built-in fallback panel listing every fatal startup data error (safe even
## when `ui_hud.json` failed to load).
func _show_fatal_data_error(errs: PackedStringArray) -> void:
	if _fatal_error_panel != null and is_instance_valid(_fatal_error_panel):
		_fatal_error_panel.queue_free()
	var backdrop := ColorRect.new()
	backdrop.name = "FatalDataErrorBackdrop"
	backdrop.color = Color(0.08, 0.05, 0.05, 0.96)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.z_index = 100
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "FatalDataErrorPanel"
	panel.custom_minimum_size = Vector2(640, 320)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.08, 0.08, 1.0)
	sb.border_color = Color(0.85, 0.30, 0.25, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override(&"panel", sb)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var heading := Label.new()
	heading.name = "FatalDataErrorTitle"
	heading.text = "Failed to load game data"
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", Color(1.0, 0.85, 0.78, 1.0))
	vbox.add_child(heading)
	var subtitle := Label.new()
	subtitle.text = "Startup halted because one or more data files under assets/data/ are invalid:"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(600, 180)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(sc)
	var body := Label.new()
	body.name = "FatalDataErrorBody"
	body.text = "\n".join(errs)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(580, 0)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	var quit_btn := Button.new()
	quit_btn.name = "FatalDataQuitButton"
	quit_btn.text = "Quit"
	quit_btn.pressed.connect(func():
		if is_inside_tree():
			get_tree().quit(1))
	vbox.add_child(quit_btn)
	_fatal_error_panel = backdrop


## Drains one-time startup quarantine/path notices from CodexStore and AchievementStore and displays
## any non-empty notices in a persistent, non-auto-dismissing UI alert (ADR-0011 §§2.6 & 5).
func _drain_profile_notices() -> Array[String]:
	var notices: Array[String] = []
	if _codex_store != null:
		var cn: String = _codex_store.take_notice()
		if cn != "":
			notices.append(cn)
	if _achievement_store != null:
		var an: String = _achievement_store.take_notice()
		if an != "":
			notices.append(an)
	if not notices.is_empty():
		_profile_notices_shown.append_array(notices)
		_show_profile_notice_alert(notices)
		_announce_polite(_t("a11y.profile_notice", {"notice": " ".join(notices)}))
	return notices


## Displays [param notices] in a persistent dismissible alert banner (never auto-dismisses on a timer).
func _show_profile_notice_alert(notices: Array[String]) -> void:
	if notices.is_empty():
		return
	if _profile_notice_panel != null and is_instance_valid(_profile_notice_panel):
		_profile_notice_panel.queue_free()
	var panel := PanelContainer.new()
	panel.name = "ProfileNoticeAlert"
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_top = BAR_TOP + _bar_h + 12.0
	panel.offset_left = -320.0
	panel.offset_right = 320.0
	panel.custom_minimum_size = Vector2(640, 0)
	panel.z_index = 60
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.12, 0.08, 0.97)
	sb.border_color = Color(0.88, 0.65, 0.25, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	panel.add_theme_stylebox_override(&"panel", sb)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var title := Label.new()
	title.name = "ProfileNoticeTitle"
	title.text = _t("ui.map.profile_data_notice")
	title.add_theme_font_size_override(&"font_size", 18)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.45, 1.0))
	vbox.add_child(title)
	var msg := Label.new()
	msg.name = "ProfileNoticeBody"
	msg.text = "\n\n".join(notices)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size = Vector2(600, 0)
	msg.add_theme_color_override("font_color", Color("#F4EAD0"))
	msg.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	vbox.add_child(msg)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_row)
	var dismiss := Button.new()
	dismiss.name = "DismissProfileNotice"
	dismiss.text = _t("ui.common.dismiss")
	TooltipLayer.set_tip(dismiss, _t("ui.map.dismiss_this_profile_notice_esc"))
	dismiss.pressed.connect(_dismiss_profile_notice)
	btn_row.add_child(dismiss)
	add_child(panel)
	_profile_notice_panel = panel


## Closes the persistent startup quarantine/path alert panel (triggered only by explicit Dismiss or Esc).
func _dismiss_profile_notice() -> void:
	if _profile_notice_panel != null and is_instance_valid(_profile_notice_panel):
		var p: PanelContainer = _profile_notice_panel
		_profile_notice_panel = null
		p.visible = false
		if p.is_inside_tree():
			p.queue_free()
		else:
			if p.get_parent() != null:
				p.get_parent().remove_child(p)
			p.call_deferred(&"free")


## Applies the scaling rule (UiScale) to the window: a smaller window gives less room, never smaller text, and the
## layout area never drops below 1280×720. Runs at start and on every resize; the saved setting is kept.
func _apply_scale() -> void:
	if _scaling:
		return   # setting the content scale raises size_changed again
	_scaling = true
	var win: Window = get_window()
	if win.min_size != Vector2i(UiScale.MIN_W, UiScale.MIN_H):
		win.min_size = Vector2i(UiScale.MIN_W, UiScale.MIN_H)
	if win.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if win.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	# Measured 2026-11-22: a zero base size makes Godot stretch from the project's default 1152x648, so the base is the
	# window's own size (no stretch) and only the content scale factor applies: layout area = window / factor.
	if win.content_scale_size != win.size:
		win.content_scale_size = win.size
	var f: float = UiScale.factor(_ui_scale_pct, win.size.x, win.size.y)
	if not is_equal_approx(win.content_scale_factor, f):
		win.content_scale_factor = f
	_scaling = false
	_layout_right_rail.call_deferred()
	_layout_bottom_toolbar.call_deferred()
	_sync_compact_windows.call_deferred(true)


## --shot-and-quit=<path>: closes the first summary, saves one frame of the map screen and quits, printing the window
## size, the layout size and the content scale (the scaling rule's on-screen check).
func _shot_and_quit(path: String) -> void:
	if not _args.has("--keep-centre"):
		_centre.hide_window()
		_on_centre_closed()
	if _args.has("--event-fixture"):   # display only: deterministic Z7 choice event with mixed odds + locked choice
		turn.window_open = true
		_centre.show_event({
			"title": _t("ui.map.an_ancient_stele_by_the_mist_gorge"),
			"text": _t("ui.map.half_buried_beneath_gnarled_pines_stands_a_c"),
			"choices": [
				{"label": _t("ui.map.trace_the_outer_inscription_carefully_and_wi")},
				{"label": _t("ui.map.channel_linh_luc_into_the_core_to_awaken_the")},
				{"label": _t("ui.map.force_open_the_sealed_stone_chamber_beneath")},
				{"label": _t("ui.map.invoke_a_ket_an_seal_to_claim_the_array_inta")},
			],
		}, [
			{"ok": true, "chance": 0.84, "text": _t("ui.map.high_chance_steady_spirit_sense_reads_the_ou"), "reason": ""},
			{"ok": true, "chance": 0.55, "text": _t("ui.map.even_chance_success_yields_deeper_insight_ba"), "reason": ""},
			{"ok": true, "chance": 0.22, "text": _t("ui.map.low_chance_the_guardian_array_still_carries"), "reason": ""},
			{"ok": false, "chance": -1.0, "text": "", "reason": _t("ui.map.requires_ket_an_realm_or_higher")},
		])
		_centre.fit_height()
		await _frames(4)
	if _args.has("--open-focus-comparison"):   # display only: Z7 FocusComparison modal for screenshot audit
		_open_comparison(turn.focus, _nearest_known_place())
		await _frames(4)
	if _args.has("--open-market"):   # display only: TextPanel Market view for the player's current place
		_sync_compact_windows(false)
		_open_market(_here_id())
		await _frames(4)
	if _args.has("--open-people"):   # display only: TextPanel People Here view for the player's current place
		_sync_compact_windows(false)
		_open_people_here(_here_id())
		await _frames(4)
	if _args.has("--sect-member-fixture"):   # display only: real Great Sect member view with rank ladder + formations taught
		_open_window("sect", "", "", _end_turn)
		await _frames(2)
		var sw: SectWindow = _win.window("sect") as SectWindow
		if sw != null:
			sw.show_view(_sect_member_fixture(), "", false)
		await _frames(4)
	# --open-window=kind[:section]: a Z6 window open in the shot; --window-chooser=slot:index opens the character
	# sheet's công pháp chooser there (design/ux/character-sheet.md screenshot criteria)
	var ow: PackedStringArray = _arg_value("--open-window", "").split(":")
	if ow[0] != "":
		_open_window(ow[0], _arg_value("--window-subject", ""), ow[1] if ow.size() > 1 else "", _end_turn)   # --window-subject=<id>
		await _frames(3)
		var ch: PackedStringArray = _arg_value("--window-chooser", "").split(":")
		if ch[0] != "" and _win.current() is CharacterWindow:
			(_win.current() as CharacterWindow).call("_open_chooser", ch[0], int(ch[1]) if ch.size() > 1 else 0)
			await _frames(3)
			_win.current().jump_to("cong_phap")
		if _args.has("--window-expand") and _win.current() is InventoryWindow:   # the first row's verbs open
			var inv_v: Dictionary = GameQuery.inventory(session)
			if not Array(inv_v.get("items", [])).is_empty():
				(_win.current() as InventoryWindow).call("_toggle_row", str(inv_v.items[0].id))
		await _frames(3)
	if _args.has("--window-actions-smoke"):   # every window command once against the real session, its first answer line
		var dv0: Dictionary = GameQuery.dao_do(session)
		var inv0: Dictionary = GameQuery.inventory(session)
		var manual: String = ""
		for it in Array(inv0.get("items", [])):
			if str(it.kind) == "cong_phap":
				manual = str(it.id)
		var steps: Array = [["character", "set_slot", ["aux", 0, "", false]], ["character", "breakthrough", [false, true]],
			["inventory", "learn", [manual]], ["inventory", "equip", ["no_such_item", ""]], ["inventory", "unequip", ["no_such_item"]],
			["inventory", "use_item", ["no_such_item", ""]], ["inventory", "nurture", ["no_such_item"]],
			["sect", "promote", []], ["sect", "join_sect", [""]], ["sect", "leave_sect", [false]],
			["abode", "raise_abode", []], ["abode", "build_work", ["tended_abode", ""]], ["abode", "formation_build", ["no_such_array"]],
			["abode", "abode_sleep", ["tended_abode", ""]], ["abode", "claim_abode", []],
			["dao_do", "tree_apply", [[int(Array(dv0.get("frontier", [0]))[0])]]]]
		for st in steps:
			_on_window_action(str(st[0]), str(st[1]), Array(st[2]))
			await _wait_job()
			await _frames(1)
			print("ACTION %s.%s -> %s" % [st[0], st[1], str(_win.current().reply_text() if _win.current() != null else "") if false else _last_action_line])
		get_tree().quit()
		return
	if _args.has("--menu-roundtrip"):   # saves, then loads that save through the menu's own jobs (game-menu.md)
		var before: Dictionary = StateSnapshot.take(session)
		_open_menu("save", null)
		_on_save_requested("Roundtrip test", "roundtrip_test")
		await _wait_job()
		await _frames(2)
		print("ROUNDTRIP save status: %s" % _menu.status_text())
		_on_load_requested("roundtrip_test")
		await _wait_job()
		await _frames(2)
		var after: Dictionary = StateSnapshot.take(session)
		print("ROUNDTRIP load: menu open %s, same player %s, same clock %s, same stones %s" % [str(_menu.visible),
			str(before.get("name") == after.get("name")), str(GameQuery.clock(session).label), str(before.get("linh_thach") == after.get("linh_thach"))])
		_centre.hide_window()
		_on_centre_closed()
		_open_menu("load", null)
		await _frames(5)
	if _args.has("--pin-nearby"):   # pins the first person at the player's place (the test run's pins live in memory)
		var near: Array = GameQuery.people_at(session, _here_id())
		if not near.is_empty():
			_on_pin(str(near[0].id), true)
		await _frames(3)
	if _arg_value("--open-person", "") != "":   # --open-person=<id>, or "here": the first person at the player's place
		var who: String = _arg_value("--open-person", "here")
		if who == "here":
			var here_people: Array = GameQuery.people_at(session, _here_id())
			who = str(here_people[0].id) if not here_people.is_empty() else ""
		if who != "":
			_open_person(who, _end_turn)
		await _frames(4)
	if _arg_value("--open-full", "") != "":   # --open-full=abode: a full screen in the shot
		_open_full(_arg_value("--open-full", "abode"))
		await _frames(4)
	if _args.has("--dao-do-plan") and _full.current() is DaoDoScreen:   # a two-step plan from the frontier and a selection
		var dv: Dictionary = GameQuery.dao_do(session)
		var fr: Array = Array(dv.get("frontier", []))
		if not fr.is_empty():
			_dao_do_screen.call("_on_click", int(fr[0]))
			await _frames(2)
			# the hover card over the next mark out from the plan (a notable when one is near)
			var cv: DaoDoCanvas = _dao_do_screen.canvas()
			var hov: int = int(fr[1]) if fr.size() > 1 else int(fr[0])
			_dao_do_screen.call("_show_card", hov, cv.screen_pos_of(hov))
		await _frames(4)
	if _args.has("--dao-do-side-trees"):   # m2-gd-007 display fixture: Side-Trees tab with technique + item trees & planned rank
		if _perk_picker != null and _perk_picker.visible:
			_perk_picker.close_picker()
		_open_full("dao_do")
		_hint_banner.clear_hint()
		await _frames(2)
		var st_fix: Dictionary = _dao_do_side_trees_fixture()
		_dao_do_screen.side_trees_reader = func() -> Dictionary: return st_fix
		var dv_st: Dictionary = GameQuery.dao_do(session)
		dv_st["points"] = int(st_fix.get("points", 8))
		dv_st["open_marks_count"] = int(st_fix.get("open_dao_marks", 5))
		dv_st["side_tree_points_spent"] = int(st_fix.get("side_tree_points_spent", 4))
		dv_st["points_total"] = int(st_fix.get("points_total", 17))
		_dao_do_screen.show_view(dv_st, DaoDoScreen.TAB_SIDE_TREES, false)
		await _frames(2)
		_dao_do_screen.side_tree_view().plan_add_rank("edge_1")
		_dao_do_screen.side_tree_view().plan_add_rank("pierce_2")
		_hint_banner.clear_hint()
		await _frames(4)
	if _args.has("--dao-do-polish"):   # m2-gd-007 display fixture: Đạo Đồ tab with D1 tab bar, D1 Points tooltip, D3 Node card & compact minimap
		if _perk_picker != null and _perk_picker.visible:
			_perk_picker.close_picker()
		_open_full("dao_do")
		_hint_banner.clear_hint()
		await _frames(2)
		var st_fix2: Dictionary = _dao_do_side_trees_fixture()
		_dao_do_screen.side_trees_reader = func() -> Dictionary: return st_fix2
		var dv_p: Dictionary = GameQuery.dao_do(session)
		dv_p["points"] = maxi(7, int(dv_p.get("points", 0)))
		dv_p["side_tree_points_spent"] = 3
		dv_p["points_total"] = int(dv_p["points"]) + int(dv_p.get("open_marks_count", 0)) + int(dv_p["side_tree_points_spent"])
		dv_p["bt_tree_summary"] = {"raw_sum": 10.5, "curved_bt_tree": 6.7, "k": 8.0}
		dv_p["capabilities"] = [
			{"id": 2, "name": "Thần Thức Phân Hóa", "name_en": "Divided Divine Sense", "rule_text": "+1 magic treasure slot and +20% divine sense.", "suppressed": false, "reason": ""},
			{"id": 20, "name": "Liễm Tức Ẩn Thân", "name_en": "Concealed Breath", "rule_text": "Others see you two stages lower; hostile events -30% frequency.", "suppressed": true, "reason": "Suppressed by Sun That Never Sets (Bất Lạc Nhật): Concealed Breath cannot act."},
		]
		_dao_do_screen.show_view(dv_p, DaoDoScreen.TAB_DAO_DO, false)
		await _frames(2)
		var fr_p: Array = Array(dv_p.get("frontier", []))
		if not fr_p.is_empty():
			_dao_do_screen.call("_on_click", int(fr_p[0]))
			await _frames(2)
			var cv_p: DaoDoCanvas = _dao_do_screen.canvas()
			var hov_p: int = int(fr_p[1]) if fr_p.size() > 1 else int(fr_p[0])
			# Anchor D3 Node card cleanly on the left on compact 1280x720 (so it sits apart from both D1 Points tooltip and Minimap)
			# and on the right-centre on 1920x1080 where there is ample horizontal width.
			var card_pt: Vector2 = Vector2(20.0, 210.0) if cv_p.size.x < 1500.0 else Vector2(cv_p.size.x * 0.58, cv_p.size.y * 0.56)
			_dao_do_screen.call("_show_card", hov_p, card_pt)
		# Open the D1 Points TooltipLayer tooltip cleanly so both D1 Points tooltip & D3 Node card are verified visually
		if _tips != null:
			var pts_ctl: Control = _dao_do_screen._counters
			var tip_dict: Dictionary = _dao_do_screen.points_tooltip_content()
			_tips.chain.open_keyboard(_tips._source_id(pts_ctl, tip_dict), tip_dict)
			_tips._root_source = pts_ctl
			_tips._sync()
			_tips._place_all()
		_hint_banner.clear_hint()
		await _frames(4)
	if _args.has("--abode-fixture"):   # AC-CA-21's grade-3 case from AbodeScreen.sample_view (display only)
		_open_full("abode")
		_full.open_view("abode", AbodeScreen.sample_view())
		await _frames(4)
	if _args.has("--inventory-fixture"):   # display only: a fuller bag than a new game carries, for the shot
		_open_window("inventory", "", "", _end_turn)
		await _frames(2)
		var iw: InventoryWindow = _win.window("inventory") as InventoryWindow
		if iw != null:
			iw.show_view(InventoryWindow.sample_view(_args.has("--crowded")), "", false)
			iw.call("_toggle_row", "a1")
		await _frames(4)
	if _args.has("--relationships-fixture"):   # display only: real people of this world with sample ties, for the shot
		_open_window("relationships", "", "", _end_turn)
		await _frames(2)
		var rw: RelationshipsWindow = _win.window("relationships") as RelationshipsWindow
		if rw != null:
			rw.show_view(_relationships_fixture(), "", false)
		await _frames(4)
	var codex_fix_val: String = _arg_value("--codex-fixture", "")
	if _args.has("--codex-fixture") or codex_fix_val != "":   # AC-CK-19 / AC-AC-20: 11-scroll ink-wash CodexWindow fixture
		var fx_book: String = codex_fix_val if codex_fix_val != "" else "secrets"
		_open_window("codex", fx_book, "", _end_turn)
		await _frames(2)
		var cw: CodexWindow = _win.window("codex") as CodexWindow
		if cw != null:
			cw.show_view(_codex_fixture(fx_book), fx_book, false)
			_win.sync_title()
		await _frames(4)
	if _args.has("--toast-fixture"):   # AC-AC-20: bottom-centre HUD ToastStack (3-capped stack above Z4)
		_toast_stack.clear_all()
		_toast_stack.set_deferred_mode(false)
		for b in _achievement_toast_fixture():
			_toast_stack.push_achievement(b)
		_toast_stack.tick(0.25)
		_layout_bottom_toolbar()
		await _frames(4)
	if _args.has("--quarantine-fixture"):   # AC-SL-25b: startup quarantine notice banner
		if _profile_notice_panel == null or not is_instance_valid(_profile_notice_panel):
			_show_profile_notice_alert([
				"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak.",
			])
		await _frames(4)
	if _args.has("--succession-fixture"):   # AC-CK-18: Continue-mode SuccessionScreen display fixture
		_open_full_fixture("succession", _succession_fixture())
		await _frames(4)
	if _args.has("--tribulation-confirm-fixture"):   # AC-TK-80..81: TribulationScreen confirmation display fixture
		_open_full_fixture("tribulation", _tribulation_confirm_fixture())
		await _frames(4)
	if _args.has("--tribulation-result-fixture"):   # AC-TK-82..83: TribulationScreen result display fixture
		_open_full_fixture("tribulation", _tribulation_result_fixture())
		await _frames(4)
	var batch_spec: String = _arg_value("--batch-fixtures", "")
	if batch_spec != "":   # single-launch batched evidence capture: tag=path,tag=path (zero temp scripts)
		for entry in batch_spec.split(",", false):
			var eq: int = entry.find("=")
			if eq <= 0:
				continue
			var tag_k: String = entry.substr(0, eq).strip_edges()
			var out_p: String = entry.substr(eq + 1).strip_edges()
			_close_full()
			_menu.close_menu()
			_win.close_panel()
			_panel.close_panel()
			_places.close_panel()
			_centre.hide_window()
			_centre.showing_event = false
			_centre.showing_mercy = false
			_perk_picker.close_picker()
			_way_glimpse_modal.close_modal()
			_tips.close_all()
			_toast_stack.clear_all()
			_hint_banner.clear_hint()
			turn.check_focus_reason = ""
			turn.check_focus_alert_id = ""
			await _frames(2)
			match tag_k:
				"tribulation_confirm":
					_open_full_fixture("tribulation", _tribulation_confirm_fixture())
				"tribulation_result":
					_open_full_fixture("tribulation", _tribulation_result_fixture())
				"codex_books":
					_open_window("codex", "secrets", "", _end_turn)
					await _frames(2)
					var cw2: CodexWindow = _win.window("codex") as CodexWindow
					if cw2 != null:
						cw2.show_view(_codex_fixture("secrets"), "secrets", false)
				"achievements_codex":
					_open_window("codex", "achievements", "", _end_turn)
					await _frames(2)
					var cw_ach: CodexWindow = _win.window("codex") as CodexWindow
					if cw_ach != null:
						cw_ach.show_view(_codex_fixture("achievements"), "achievements", false)
						_win.sync_title()
				"achievements_toast":
					_toast_stack.clear_all()
					_toast_stack.set_deferred_mode(false)
					for b in _achievement_toast_fixture():
						_toast_stack.push_achievement(b)
					_toast_stack.tick(0.25)
					_layout_bottom_toolbar()
				"achievements_quarantine":
					_show_profile_notice_alert([
						"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak.",
					])
				"codex_succession":
					_open_full_fixture("succession", _succession_fixture())
					_succession_screen.select_heir("h_kd")
					_succession_screen.set_perk_extra(1)
				"events_card":
					var efx: Dictionary = _event_card_fixture()
					_centre.show_event(efx.event, efx.odds)
				"events_mercy":
					var mfx: Dictionary = _event_mercy_fixture()
					_centre.show_mercy_result(mfx.title, mfx.check_line, mfx.effect_lines, mfx.outcome_text, mfx.mercy_info)
				"quests_offer":
					_open_window("quests", "", "offers", _end_turn)
					await _frames(2)
					var qw_o: GameWindow = _win.window("quests")
					if qw_o != null:
						qw_o.show_view(_quests_offer_fixture(), "offers", false)
						_win.sync_title()
				"quests_journal":
					_open_window("quests", "", "journal", _end_turn)
					await _frames(2)
					var qw_j: GameWindow = _win.window("quests")
					if qw_j != null:
						qw_j.show_view(_quests_journal_fixture(), "journal", false)
						_win.sync_title()
					_outliner.set_open(true)
					_outliner.show_view(_outliner_quests_fixture())
				"news_chronicle":
					_open_window("news", "", "all", _end_turn)
					await _frames(2)
					var nw: GameWindow = _win.window("news")
					if nw != null:
						nw.show_view(_news_chronicle_fixture(), "all", false)
						_win.sync_title()
				"beasts_tab1", "beasts_tab2", "beasts_picker":
					_close_z7_companion_modals()
					_sync_compact_windows(false)
					var bfx: Dictionary = _BeastsWindow.sample_view()
					if _beasts_win != null and "cfg" in _beasts_win:
						_beasts_win.set("cfg", _wcfg)
					var sec_b: String = "insects" if tag_k == "beasts_tab2" else "beasts"
					_win.open_view("beasts", bfx, sec_b, _end_turn)
					await _frames(2)
					if tag_k == "beasts_picker" and _mat_picker != null:
						var pfx: Dictionary = _BeastsWindow.sample_material_picker_view("colony")
						_mat_picker.call("open_picker", pfx, {"title": _t("ui.map.devouring_evolution_thiet_khai_giap_trung_t2"), "current_count": 620}, _end_turn)
						_mat_picker.call("set_item_qty", "m_tukim", 1)
						_process_dim()
						await _frames(2)
				"talisman_tab1", "talisman_tab2", "talisman_tab3", "talisman_confirm_seal", "talisman_locked_tab3":
					var tvar: String = "default"
					if tag_k == "talisman_tab2":
						tvar = "tab2"
					elif tag_k == "talisman_tab3":
						tvar = "tab3"
					elif tag_k == "talisman_confirm_seal":
						tvar = "confirm_seal"
					elif tag_k == "talisman_locked_tab3":
						tvar = "locked_tab3"
					_talisman_screen.preview_reader = Callable()
					_talisman_screen.seal_preview_reader = Callable()
					_talisman_screen.reduced_motion = true
					_talisman_screen.layout_w = get_viewport_rect().size.x
					var tfx: Dictionary = _TalismanScreen.sample_view(tvar)
					_open_full_fixture("talismans", tfx)
				"talisman_touchpoints_combat":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					var cv_tp: Dictionary = GameQuery.character(session, "")
					cv_tp["talisman_pouch"] = {
						"slotted_combat": [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "guard_spec": [{"read": "fight.time", "op": ">=", "value": 5.0}]},
						],
						"slot_cap": 2,
						"free_slots_talisman": 1,
						"fight_stock_cap": 3,
						"slotted_phu_bao": {
							"item_id": "pb_fx_1",
							"name": "Thanh Long Kiếm Phù Bảo",
							"tier": 3,
							"charges": 2,
							"max_charges": 3,
							"blind_auto_arm": true,
							"pb_windup_s": 1.5,
							"qi_cost_share": 0.35,
							"guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}],
						},
						"owned_combat": [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "slotted": true},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "slotted": true},
							{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "owned_qty": 6, "slotted": false},
						],
						"owned_phu_baos": [
							{"item_id": "pb_fx_1", "name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "charges": 2, "max_charges": 3, "slotted": true},
						],
						"realm_index": 2,
					}
					_win.open_view("character", cv_tp, "formation", _end_turn)
					var cw_cur: Node = _win.current()
					if cw_cur is CharacterWindow:
						(cw_cur as CharacterWindow).set_guard_inspector_open(true, "phu_bao")
						await _frames(2)
						if (cw_cur as CharacterWindow).compact:
							var tp_row: Control = (cw_cur as CharacterWindow).find_child("TalismanPouchRow", true, false) as Control
							if tp_row != null:
								(cw_cur as CharacterWindow).scroll.ensure_control_visible(tp_row)
						else:
							var gi_p: Control = (cw_cur as CharacterWindow).find_child("GuardInspectorPanel", true, false) as Control
							if gi_p != null:
								(cw_cur as CharacterWindow).scroll.ensure_control_visible(gi_p)
					await _frames(2)
				"talisman_touchpoints_fight":
					_close_full()
					_win.close_panel()
					var pl_port: Dictionary = GameQuery.character(session, "").get("portrait", {})
					var fx_fight: Dictionary = {
						"winner": "A", "ending": "knockout", "seconds": 12.0,
						"a": {"name": "Lâm Phong", "realm": "Trúc Cơ", "roots": "Kim · Hỏa", "portrait": pl_port, "max_hp": 1200.0, "max_qi": 800.0, "arts": [], "wards": []},
						"b": {"name": "Hắc Sát Đạo Nhân", "realm": "Trúc Cơ", "roots": "Thổ", "portrait": pl_port, "max_hp": 1100.0, "max_qi": 700.0, "arts": [], "wards": []},
						"rows": [
							{"t_ms": 0, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [1200.0, 800.0]},
							{"t_ms": 0, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [1100.0, 700.0]},
							{"t_ms": 2000, "side": "A", "other": "B", "kind": "pb_start", "art": "phu_bao", "values": [240.0, 95.0, 3500.0]},
							{"t_ms": 4000, "side": "A", "other": "B", "kind": "talisman", "art": "kim_cuong", "values": []},
							{"t_ms": 12000, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [910.0, 420.0]},
							{"t_ms": 12000, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [0.0, 120.0]},
						],
					}
					fx_fight["blind"] = true
					fx_fight["tribulation_wave"] = 2
					fx_fight["tribulation_wave_count"] = 3
					if fx_fight.get("a") is Dictionary:
						var fa: Dictionary = fx_fight["a"] as Dictionary
						fa["talismans"] = [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "remaining": 3},
						]
						fa["phu_bao"] = {"name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "owner_realm": 2, "gap": 1, "charges": 2, "start_charges": 3, "max_charges": 3, "armed": true}
					fx_fight["talisman_usages"] = [
						{"template": "kim_cuong", "name": "Kim Cương Phù", "fired": 2, "preserved": 1},
					]
					fx_fight["phu_bao_charges_used"] = 1
					fx_fight["blood_essence_hp_paid"] = 95.0
					fx_fight["talisman_non_fire_reasons"] = {
						"A": ["Guard not met", "Blind Auto-Arm OFF"],
						"B": [],
					}
					_fight.open_fight(fx_fight, "Blind")
					_fight._skip()
					await _frames(2)
				"talisman_touchpoints_inventory":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					var inv_fx: Dictionary = InventoryWindow.sample_view(false)
					var items_fx: Array = Array(inv_fx.get("items", []))
					items_fx.append({
						"id": "pb_inv_1", "kind": "talisman", "template": "phu_bao", "name": "Thanh Long Kiếm Phù Bảo",
						"rarity": 5, "qty": 1, "is_phu_bao": true, "charges": 2, "max_charges": 3, "base_value": 1500,
						"equipped": false, "slot": "", "known": false, "fact": "Phù Bảo · 2/3 charges",
						"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/talisman_pha_canh.png",
					})
					items_fx.append({
						"id": "pat_inv_1", "kind": "talisman_pattern", "template": "kim_cuong", "name": "Kim Cương Phù Pattern",
						"rarity": 3, "qty": 1, "equipped": false, "slot": "", "known": false, "fact": "Pattern · T2",
						"fits": [], "displaces": {}, "compare": [], "verbs": [{"id": "learn_talisman_pattern", "label": "Learn Pattern", "reason": ""}],
						"icon": "res://assets/icons/items/talisman_pha_canh.png",
					})
					items_fx.append({
						"id": "mat_res_1", "kind": "material", "name": "Lôi Kích Mộc", "rarity": 4, "qty": 1,
						"reserved_sealing": true, "sellable": false, "equipped": false, "slot": "", "known": false,
						"fact": "Reserved for sealing", "fits": [], "displaces": {}, "compare": [], "verbs": [],
						"icon": "res://assets/icons/items/material_tinh_thiet.png",
					})
					inv_fx["items"] = items_fx
					inv_fx = InventoryWindow.enrich_from_talismans(inv_fx, {"templates": [], "known_patterns": []}, {"slotted_phu_bao": {"item_id": "pb_inv_1"}})
					_win.open_view("inventory", inv_fx, "talisman", _end_turn)
					var iw_cur: Node = _win.current()
					if iw_cur is InventoryWindow:
						(iw_cur as InventoryWindow)._toggle_row("pb_inv_1")
					await _frames(2)
				"market_desktop":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					if _market_win != null:
						_market_win.cfg = _wcfg
					var mv_desk: Dictionary = MarketWindow.sample_view("plain", false)
					_win.open_view("market", mv_desk, "buy", _end_turn)
					if _market_win != null:
						_market_win.select_item("mat_1", "buy")
					await _frames(3)
				"market_compact_720p":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					if _settings != null:
						_settings.set_value("spirit_stone_format", "graded")
					_stones.show_value(HudReadouts.decompose_lt(999999, "graded", false, true), "▲", _t("ui.map.linh_thach") + " " + HudReadouts.format_stones_tooltip(999999))
					if _market_win != null:
						_market_win.cfg = _wcfg
					var mv_cmp: Dictionary = MarketWindow.sample_view("graded", false)
					_win.open_view("market", mv_cmp, "buy", _end_turn)
					if _market_win != null:
						_market_win.select_item("mat_1", "buy")
					await _frames(3)
				"market_pavilion_and_claim":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					if _market_win != null:
						_market_win.cfg = _wcfg
					var mv_pav: Dictionary = MarketWindow.sample_view("plain", false)
					_win.open_view("market", mv_pav, "pavilion", _end_turn)
					if _market_win != null:
						_market_win.set_claim_box_open(true)
						_market_win.select_item("pw_1", "pawn")
						var pb_btn: Button = _market_win.find_child("PawnCommitBtn", true, false) as Button
						if pb_btn != null:
							pb_btn.pressed.emit()
					await _frames(3)
				"barter_desktop", "barter_compact_720p", "barter_tier1_desktop":
					_close_full()
					_fight.close_screen()
					_sync_compact_windows(false)
					if _barter_win != null:
						_barter_win.cfg = _wcfg
					var bv_fx: Dictionary = BarterWindow.sample_view("plain", false, 18)
					var b_sec: String = "tier1" if tag_k == "barter_tier1_desktop" else "tier2"
					_win.open_view("barter", bv_fx, b_sec, _end_turn)
					if _barter_win != null:
						if tag_k == "barter_tier1_desktop":
							_barter_win.select_tier1_item("t1_pill_1", "buy")
						else:
							_barter_win.toggle_player_item("p_sword_1")
							_barter_win.toggle_npc_item("n_mirror_1")
							_barter_win.apply_appraisal(Dictionary(bv_fx.get("sample_appraisal", {})))
							_barter_win.match_balance()
					await _frames(3)
				"auction_live", "auction_settled", "auction_summary", "auction_compact_720p":
					_close_full()
					_fight.close_screen()
					_win.close_panel()
					if _auction_screen != null:
						_auction_screen.cfg = _wcfg
					var avar: String = "live"
					if tag_k == "auction_settled":
						avar = "lot_settled"
					elif tag_k == "auction_summary":
						avar = "concluded"
					var av_fx: Dictionary = AuctionHouse.sample_view(avar, "plain")
					_open_full_fixture("auction", av_fx)
					await _frames(3)
				"birth_perk_picker":
					_close_full()
					_fight.close_screen()
					_win.close_panel()
					var bp_view: Dictionary = _PerkPickerOverlay.sample_view("birth_fated", gd)
					_perk_picker.open_picker(bp_view, _end_turn)
					_perk_picker.select_perk("dao_cot")
					_process_dim()
					await _frames(4)
				"succession_perk_picker":
					_close_full()
					_fight.close_screen()
					_win.close_panel()
					var sp_view: Dictionary = _PerkPickerOverlay.sample_view("succession_heir", gd)
					sp_view["resumed"] = true
					_perk_picker.open_picker(sp_view, _end_turn)
					_perk_picker.select_perk("thien_do_ky_duyen")
					_process_dim()
					await _frames(4)
				"the_way_tab":
					_perk_picker.close_picker()
					_way_glimpse_modal.close_modal()
					_open_full("dao_do")
					_hint_banner.clear_hint()
					await _frames(2)
					var wf: Dictionary = _the_way_tab_fixture()
					var st_wf: Dictionary = _dao_do_side_trees_fixture()
					_dao_do_screen.side_trees_reader = func() -> Dictionary: return st_wf
					_dao_do_screen.ways_reader = func() -> Dictionary: return wf
					_dao_do_screen.way_effect_rules = _way_effect_rules_map()
					var dv_w: Dictionary = GameQuery.dao_do(session)
					dv_w["points"] = int(wf.get("points", 5))
					dv_w["open_marks_count"] = int(wf.get("open_dao_marks", 12))
					dv_w["side_tree_points_spent"] = int(wf.get("side_tree_points_spent", 4))
					dv_w["way_points_spent"] = int(wf.get("way_points_spent", 26))
					dv_w["points_total"] = int(wf.get("points_total", 47))
					_dao_do_screen.show_view(dv_w, DaoDoScreen.TAB_THE_WAY, false)
					await _frames(2)
					var wgv: WayGraphView = _dao_do_screen.way_graph_view()
					wgv.fit_graph()
					# Plan a 2-node (4 pts) route in Kiếm Đạo (nodes #2 & #11 on Sword Heart branch), leaving 1 pt unspent
					# so adjacent frontier nodes display shortfall markers (-1), and inspect Nhất Kiếm (#155)
					wgv.plan_route_to(11)
					await _frames(2)
					wgv.fit_graph()
					var wcan: Control = wgv.graph_canvas()
					var card_anchor: Vector2 = Vector2(12.0, 12.0) if wcan.size.x < 1200.0 else Vector2(20.0, 18.0)
					wgv.call("_show_card", 155, card_anchor)
					# Open compact TooltipLayer capstone breakdown anchored to the Way header's Capstones button (top-right)
					if _tips != null and wgv._btn_capstones != null:
						var ctip: Dictionary = wgv.capstone_tooltip_content()
						_tips.chain.open_keyboard(_tips._source_id(wgv._btn_capstones, ctip), ctip)
						_tips._root_source = wgv._btn_capstones
						_tips._sync()
						_tips._place_all()
					_hint_banner.clear_hint()
					await _frames(4)
				"the_way_glimpse_modal":
					_close_full()
					_fight.close_screen()
					_win.close_panel()
					_perk_picker.close_picker()
					var gm_view: Dictionary = _WayGlimpseModal.sample_view(gd, ["kiem", "hoa", "thoi"])
					_way_glimpse_modal.open_modal(gm_view, _end_turn)
					_way_glimpse_modal.select_way("kiem")
					_process_dim()
					await _frames(3)
					# Open compact TooltipLayer card breakdown: on 1080p beside card 3 (right margin),
					# on 720p anchored at bottom-right beside Decline so all 3 cards' names/titles/requirements/descriptions stay 100% readable
					if _tips != null:
						var is_wide: bool = get_viewport_rect().size.x >= 1500.0
						var tip_src: Control = _way_glimpse_modal.card_control("thoi") if is_wide else _way_glimpse_modal._decline_btn
						var gtip: Dictionary = _way_glimpse_modal.card_tooltip_content("thoi")
						if tip_src != null and not gtip.is_empty():
							if not is_wide:
								gtip["summary"] = ""
								gtip["lines"] = Array(gtip.get("lines", [])).slice(0, 2)
							_tips.chain.open_keyboard(_tips._source_id(tip_src, gtip), gtip)
							_tips._root_source = tip_src
							_tips._sync()
							_tips._place_all()
					_hint_banner.clear_hint()
					await _frames(4)
				"character_fate_tab":
					_close_full()
					_fight.close_screen()
					_perk_picker.close_picker()
					_sync_compact_windows(false)
					var cf_view: Dictionary = GameQuery.character(session, "")
					if cf_view.get("fate") is Dictionary:
						var cf_fate: Dictionary = (cf_view["fate"] as Dictionary).duplicate(true)
						var dc_def: Dictionary = ProgressionEdges.perk(gd, "dao_cot")
						cf_fate["perks"] = [{
							"id": "dao_cot",
							"name": str(dc_def.get("name", "Đạo Cốt Thiên Sinh")),
							"text": str(dc_def.get("desc", "")),
						}]
						cf_fate["edge_on"] = true
						cf_fate["gate_bonus_pp"] = ProgressionEdges.protagonist_gate_bonus(gd, 0)
						cf_fate["co_duyen_left"] = ProgressionEdges.co_duyen_limit(gd, 0)
						cf_fate["co_duyen_limit"] = ProgressionEdges.co_duyen_limit(gd, 0)
						cf_view["fate"] = cf_fate
					_win.open_view("character", cf_view, "fate", _end_turn)
					await _frames(4)
				"talisman_touchpoints_travel":
					_close_full()
					_fight.close_screen()
					_win.close_panel()
					var topts: Array = [
						{"id": "cultivate", "label": _t("ui.map.cultivate"), "note": _t("ui.map.one_season_here"), "enabled": true},
						{
							"id": "travel:north_city", "label": _t("ui.map.travel_to_bac_minh_thanh"), "note": _t("ui.map.market_bounties"), "enabled": true,
							"travel_talismans": {
								"held_suc_dia": 2, "held_an_than": 3, "suc_dia_on": true, "an_than_on": true,
								"is_teleport_array": false, "base_seasons": 2.5, "base_stretches": 5, "base_hazard_pct": 35.0,
							},
						},
					]
					_comparison.open(topts, "travel:north_city")
					await _frames(2)
				"refining_tab1", "refining_tab2", "refining_tab3", "refining_tab4", "refining_result":
					var rfx: Dictionary = _RefiningWindow.sample_view()
					_refining_screen.preview_reader = Callable()
					_refining_screen.autofill_reader = Callable()
					_refining_screen.dismiss_result_card()
					_refining_screen.tab_idx = _RefiningWindow.TAB_FORGE
					_refining_screen.sub_mode = _RefiningWindow.SUB_TIER_RAISE
					_refining_screen.selected_mats = {"m_han_thiet": 14}
					_refining_screen.forge_bound_mode = false
					_refining_screen.tier = 2
					match tag_k:
						"refining_tab2":
							_refining_screen.tab_idx = _RefiningWindow.TAB_BLUEPRINTS
							_refining_screen.show_unknown_codex = true
							_refining_screen.selected_mats = {"m_han_thiet": 8, "m_thuy_ngoc": 1}
						"refining_tab3":
							_refining_screen.tab_idx = _RefiningWindow.TAB_UPGRADE
							_refining_screen.sub_mode = _RefiningWindow.SUB_TIER_RAISE
							_refining_screen.selected_mats = {"m_han_thiet": 6, "m_thuy_ngoc": 1}
						"refining_tab4":
							_refining_screen.tab_idx = _RefiningWindow.TAB_NATAL
							_refining_screen.selected_mats = {}
					_open_full_fixture("refining", rfx)
					if tag_k == "refining_result":
						_refining_screen.show_attempt_result({
							"ok": true,
							"outcome_kind": "crit",
							"crit": true,
							"chance": 0.873,
							"item_id": "a_natal_sword",
							"fuel_burned": 1730,
							"commission_fee": 0,
							"xp_gained": 140.0,
							"leveled_up": true,
							"old_level": 6,
							"new_level": 7,
							"lines": ["Khí Vận Crit! Forged Cực phẩm Thanh Phong Phi Kiếm."],
						})
				"refining_inv_char":
					var inv_fx: Dictionary = InventoryWindow.sample_view(false)
					inv_fx["refining_ready"] = true
					inv_fx["refining_locks"] = {"event_waiting": false, "focus_yield_share": 1.0, "can_timed_action": true, "can_free_action": true}
					inv_fx["natal"] = {"natal_item_id": "a1", "natal_seasons": 14, "natal_paused": false, "natal_bonus_pct": 14.5}
					(inv_fx["items"][0] as Dictionary)["is_natal"] = true
					(inv_fx["items"][0] as Dictionary)["bound"] = true
					(inv_fx["items"][0] as Dictionary)["can_discard"] = true
					(inv_fx["items"][0] as Dictionary)["verbs"] = [
						{"id": "unequip", "label": "Unequip", "reason": ""},
						{"id": "attune_natal", "label": "Attune Natal… (1 season)", "reason": ""},
						{"id": "upgrade_temper", "label": "Upgrade / Temper…", "reason": ""},
						{"id": "discard_bound", "label": "Discard / Relinquish", "reason": ""},
					]
					inv_fx["items"].append({
						"id": "bp_demo", "kind": "artifact_blueprint", "name": "Hàn Giang Ngư Kiếm Đồ Phổ",
						"rarity": 3, "text": "Repeatable blueprint", "qty": 1, "equipped": false, "slot": "",
						"known": false, "fact": "blueprint · grade 2", "fits": [], "displaces": {},
						"compare": [], "verbs": [{"id": "learn_blueprint", "label": "Learn Blueprint", "reason": ""}],
						"icon": "res://assets/icons/items/missing_icon_placeholder.png",
					})
					_open_window("inventory", "", "", _end_turn)
					await _frames(2)
					var iw_ref: InventoryWindow = _win.window("inventory") as InventoryWindow
					if iw_ref != null:
						iw_ref.show_view(inv_fx, "", false)
						iw_ref.call("_toggle_row", "a1")
				"refining_char":
					var cv_ref: Dictionary = CharacterWindow.enrich_from_refining(GameQuery.character(session, ""), _RefiningWindow.sample_view())
					cv_ref["gear"] = [{
						"id": "a_natal_sword", "name": "Thanh Phong Phi Kiếm", "slot": "weapon", "rarity": 4,
						"is_natal": true, "natal_seasons": 14, "natal_paused": false, "natal_bonus_pct": 14.5,
						"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					}]
					_open_window("character", "", "equipment", _end_turn)
					await _frames(2)
					var cw_ref: CharacterWindow = _win.window("character") as CharacterWindow
					if cw_ref != null:
						cw_ref.show_view(cv_ref, "equipment", false)
				"guidance_hud_z1a_hints":
					_toast_stack.clear_all()
					_toast_stack.set_deferred_mode(false)
					var sample_alerts: Array = [
						{"id": "event_waiting", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "event", "summary": _t("ui.map.event_waiting_rival_scout_on_the_ridge"), "target_window": "event", "escalate_seasons": 0},
						{"id": "lifespan_low", "group": "warning", "kind": "warning", "severity": "warn", "icon_key": "lifespan", "summary": _t("ui.map.little_lifespan_left_9_remaining"), "target_window": "character", "target_subject": "lifespan", "escalate_seasons": 2},
						{"id": "bottleneck_ready", "group": "warning", "kind": "bottleneck", "severity": "warn", "icon_key": "bottleneck", "summary": _t("ui.map.cultivation_full_breakthrough_ready"), "target_window": "character", "target_subject": "cultivation", "escalate_seasons": 2},
						{"id": "herbs_ripe", "group": "opportunity", "kind": "harvest", "severity": "info", "icon_key": "harvest", "summary": _t("ui.map.spirit_field_herbs_ready_to_harvest"), "target_window": "abode", "escalate_seasons": 0},
						{"id": "dao_do_points", "group": "opportunity", "kind": "dao_do", "severity": "info", "icon_key": "dao_do", "summary": _t("ui.map.unspent_ao_o_points_available"), "target_window": "dao_do", "escalate_seasons": 0},
						{"id": "auction_open", "group": "opportunity", "kind": "market", "severity": "info", "icon_key": "auction", "summary": _t("ui.map.triennial_pavilion_auction_is_open"), "target_window": "market", "escalate_seasons": 0},
					]
					var avail_fx: float = 520.0 if _is_compact() else 720.0
					_alert_row.show_alerts(sample_alerts, _is_compact(), avail_fx)
					_position_alert_row()
					turn.check_focus_reason = _t("ui.map.bottleneck_reached")
					turn.reminder_alerts = [sample_alerts[3], sample_alerts[4]]
					_refresh_turn_button()
					_toast_stack.push_toast({"text": _t("ui.map.free_action_120_linh_thach_bought_azure_spir")})
					_toast_stack.tick(0.15)
					_hint_banner.show_hint({
						"id": "hint_first_focus_turn",
						"summary": _t("ui.map.pick_a_season_focus_at_bottom_right_then_pre"),
						"wiki_key": "mua",
					})
					_layout_bottom_toolbar()
				"guidance_plant_plan":
					_abode_screen.manual_sow_evaluator = func(_pi: int, _hid: String) -> Dictionary:
						return {"ok": true, "downgrade": true, "b_plan": 2, "b_manual": 1, "warning": _t("ui.map.manual_sow_drops_full_pill_batches_from_2_to")}
					_open_full_fixture("abode", AbodeScreen.sample_plant_plan_view())
					_position_alert_row()
					var ab_node: AbodeScreen = _full.current() as AbodeScreen
					if ab_node != null:
						await _frames(3)
						var scs: Array = ab_node.find_children("*", "ScrollContainer", true, false)
						var sec_pp: Control = ab_node.find_child("Section_plant_plan", true, false) as Control
						if not scs.is_empty() and sec_pp != null:
							var sc_ab: ScrollContainer = scs[0] as ScrollContainer
							sc_ab.scroll_vertical = int(maxf(0.0, sec_pp.get_global_rect().position.y - sc_ab.get_global_rect().position.y + sc_ab.scroll_vertical - 12.0))
				"guidance_fight_prep_foreseen_vs_ambush_w6":
					var g_ev := {
						"title": _t("ui.map.ambush_on_the_misty_ridge"),
						"text": _t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
						"choices": [
							{"index": 0, "text": _t("ui.map.stand_and_fight_foreseen_duel"), "label": _t("ui.map.stand_and_fight_foreseen_duel"), "hint": _t("ui.map.foreseen_combat_laid_formation_simulated_tri"), "enabled": true},
							{"index": 1, "text": _t("ui.map.break_through_the_flank_ambush_clash"), "label": _t("ui.map.break_through_the_flank_ambush_clash"), "hint": _t("ui.map.ambush_combat_qualitative_band_only_zero_per"), "enabled": true},
						],
					}
					var g_odds := [
						{
							"has_fight": true,
							"fight_odds": {
								"mode": "trial_fights", "situation": "foreseen", "p_hat": 0.74, "chance": 0.74, "ci_95": 0.06, "ci_half_width": 0.06, "wilson_lo": 0.65,
								"samples": 24, "enemy_talisman_caution": false, "alarm_stepped": true,
							},
						},
						{
							"has_fight": true,
							"fight_odds": {
								"mode": "qualitative_band", "situation": "ambush", "chance": -1.0, "band_key": "even", "band": "even",
								"e_qual": 0.52, "enemy_talisman_caution": true, "alarm_stepped": false,
							},
						},
					]
					_current_event_view = g_ev.duplicate(true)
					_current_event_odds = g_odds.duplicate(true)
					_centre.show_event(g_ev, g_odds)
					_apply_guidance_event_card(g_ev, g_odds)
					_hint_banner.clear_hint()
					_process_dim()
				"guidance_diagram_presets":
					var cv_dp: Dictionary = GameQuery.character(session, "")
					cv_dp["formations"] = CharacterWindow.sample_dual_presets_formations()
					_open_window("character", "", "formation", _end_turn)
					await _frames(2)
					var cw_dp: CharacterWindow = _win.window("character") as CharacterWindow
					if cw_dp != null:
						cw_dp.show_view(cv_dp, "formation", false)
					_position_alert_row()
				"l10n_typo_map":
					TranslationServer.set_locale("vi")
					if _settings != null:
						_settings.set_value("spirit_stone_format", "graded")
					_stones.show_value(HudReadouts.decompose_lt(99999, "graded", false, true), "▲", _t("ui.map.linh_thach") + " 99.999")
					_box_sect.visible = true
					_box_sect.show_value("1.240", "▲", _t("ui.hud.box.sect"))
					TooltipLayer.set_tip(_stones, {
						"title": "Lạc Hà Tông (落霞宗) · Ầ Ấ Ẩ Ẫ Ậ Ự",
						"fact": "Thiên Nguyên 1204 · Xuân · 9,9Th ▲",
						"summary": "Vân Hải Chi Địa — kiểm chứng không tofu & nghiêng thật.",
						"body": [
							{"type": "text", "text": "Tông môn: "},
							{"type": "link", "kind": "sect", "key": "sect", "text": "Lạc Hà Tông (落霞宗)"},
							{"type": "text", "text": " tại "},
							{"type": "link", "kind": "place", "key": "place", "text": "Thanh Vân Phong (青雲峰)"},
							{"type": "text", "text": " · Ngũ hành: 金 木 水 火 土 · 宗 · UI: ✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖"},
						],
						"lines": ["Chữ nghiêng Literata Italic VF & Hán tự không tofu (G_tofu = 0)."],
					})
					_stones.grab_focus()
					await _frames(2)
					await _key(KEY_Q)
					await _frames(3)
				"l10n_typo_char":
					TranslationServer.set_locale("vi")
					if _settings != null:
						_settings.set_value("spirit_stone_format", "graded")
					_stones.show_value(HudReadouts.decompose_lt(999999999, "graded", false, true), "▲", _t("ui.map.linh_thach") + " 999.999.999")
					_box_sect.visible = true
					_box_sect.show_value("1.240", "▲", _t("ui.hud.box.sect"))
					_open_window("character", "", "", _end_turn)
					await _frames(3)
				"l10n_typo_rel":
					TranslationServer.set_locale("vi")
					if _settings != null:
						_settings.set_value("spirit_stone_format", "graded")
					_stones.show_value(HudReadouts.decompose_lt(99999, "graded", false, true), "▲", _t("ui.map.linh_thach") + " 99.999")
					_open_window("relationships", "", "", _end_turn)
					await _frames(2)
					var rw_l10n: RelationshipsWindow = _win.window("relationships") as RelationshipsWindow
					if rw_l10n != null:
						rw_l10n.show_view(_relationships_fixture(), "", false)
					await _frames(3)
				"tooltip_demo_release":
					_tips.close_all()
					_hint_banner.clear_hint()
					await _frames(3)
					_stones.grab_focus()
					await _frames(2)
					await _key(KEY_Q)
					for _lvl in 4:
						await _key(KEY_ENTER)
					await _frames(3)
				"l10n_sweep_map":
					_box_sect.visible = true
					_box_sect.show_value(_loc().fmt.format_int(1240), "▲", _t("ui.hud.box.sect"))
					_hint_banner.clear_hint()
				"l10n_sweep_menu_settings":
					_open_menu("settings", _end_turn)
					await _frames(3)
					var sc_m: ScrollContainer = _menu.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer if not _menu.find_children("*", "ScrollContainer", true, false).is_empty() else null
					if sc_m != null:
						sc_m.scroll_vertical = 9999
				"l10n_sweep_menu_load":
					_open_menu("load", _end_turn)
					_menu.saves = [
						{
							"slot": "slot_w8_sweep",
							"name": "Lâm Phong — Xuân 1204",
							"player": "Lâm Phong",
							"realm": "Core Formation",
							"date": "Year 1204, Spring",
							"year": 1204,
							"season": 0,
							"realm_index": 2,
							"stage": 1,
							"saved_at": "2026-12-02 09:00",
							"mismatch": false,
						},
						{
							"slot": "slot_legacy_sweep",
							"name": "Cố Nhân",
							"player": "Cố Nhân",
							"realm": "Trúc Cơ",
							"date": "Thiên Nguyên 1201 · Thu",
							"saved_at": "2026-11-20 18:30",
							"mismatch": false,
						},
					]
					_menu.open_menu("load", _end_turn)
				"l10n_sweep_person":
					var near_p: Array = GameQuery.people_at(session, _here_id())
					if not near_p.is_empty():
						var target_id: String = str((near_p[0] as Dictionary).get("id", ""))
						if target_id != "":
							_open_person(target_id, _end_turn)
							await _frames(3)
							_win.show_reply([
								_t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
								_t("ui.way.capstones_summary", {"cost": 2}),
							])
					else:
						_open_window("character", "", "", _end_turn)
				"l10n_sweep_inventory":
					_open_window("inventory", "", "", _end_turn)
				"l10n_sweep_quests":
					_open_window("quests", "", "journal", _end_turn)
				"l10n_sweep_rankings":
					_open_window("rankings", "", "", _end_turn)
				"l10n_sweep_wiki":
					_open_wiki("linh_thach")
				"l10n_sweep_refining":
					_refining_screen.preview_reader = Callable()
					_refining_screen.autofill_reader = Callable()
					_refining_screen.dismiss_result_card()
					_refining_screen.tab_idx = _RefiningWindow.TAB_FORGE
					_open_full_fixture("refining", _RefiningWindow.sample_view())
				"l10n_sweep_codex":
					_open_window("codex", "achievements", "", _end_turn)
					await _frames(2)
					var cw_s: CodexWindow = _win.window("codex") as CodexWindow
					if cw_s != null:
						cw_s.show_view(_codex_fixture("achievements"), "achievements", false)
						_win.sync_title()
					_toast_stack.clear_all()
					_toast_stack.set_deferred_mode(false)
					var toasts_s: Array = _achievement_toast_fixture()
					if not toasts_s.is_empty():
						_toast_stack.push_achievement(toasts_s[0])
					_toast_stack.tick(0.25)
					_layout_bottom_toolbar()
				"gp_map_far":
					_setup_gp_map_far_fixture()
					await _frames(4)
				"gp_map_near":
					_setup_gp_map_near_fixture()
					await _frames(4)
				"gp_province":
					_setup_gp_province_fixture()
					await _frames(4)
				"gp_abode":
					_setup_gp_abode_fixture()
					await _frames(4)
					_scroll_gp_abode_fixture()
					await _frames(3)
				_:
					continue
			await _frames(8)
			await RenderingServer.frame_post_draw
			var abs_out: String = ProjectSettings.globalize_path(out_p)
			DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
			get_viewport().get_texture().get_image().save_png(abs_out)
			print("BATCH_SHOT %s -> %s (%s)" % [tag_k, abs_out, str(get_viewport_rect().size)])
		get_tree().quit()
		return
	if _arg_value("--open-menu", "") != "":   # --open-menu=menu|save|load|settings: the game menu in the shot
		_open_menu(_arg_value("--open-menu", "menu"), null, _args.has("--menu-fight"))
		await _frames(5)
	if _args.has("--formations-fixture"):   # display only: a few more known formations for the Combat tab's shot
		for fid in ["luong_nghi", "tam_tai", "loi_dinh", "ngu_hanh", "quy_giap"]:   # Five Phases and Turtle Shell cannot be set yet
			session.learn_diagram(fid)
		session.set_diagram(_arg_value("--formation", "luong_nghi"))
		_open_window("character", "", "formation", _end_turn)
		await _frames(4)
	if _args.has("--formation-gallery"):   # every catalogue formation on the in-engine board (the port check of the figures)
		var grid := GridContainer.new()
		grid.columns = 10
		grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		grid.add_theme_constant_override("h_separation", 2)
		grid.add_theme_constant_override("v_separation", 2)
		add_child(grid)
		for fv in GameQuery.formation_catalogue(session):
			var b := FormationBoard.new()
			b.node_px = 12.0
			b.labels = false
			b.custom_minimum_size = Vector2(get_viewport_rect().size.x / 10.0 - 2.0, get_viewport_rect().size.y / 5.0 - 2.0)
			b.show_view(fv)
			grid.add_child(b)
		await _frames(4)
	if _args.has("--practice-fight"):   # the fight screen in the shot: a practice fight with the first person here, played
		var here_people: Array = GameQuery.people_at(session, _here_id())   # to --fight-at-ms (default 6000)
		if not here_people.is_empty():
			_open_practice_fight(str(here_people[0].id))
			await _frames(3)
			_fight.call("_seek", float(_arg_value("--fight-at-ms", "6000")))
			await _frames(4)
	if _args.has("--open-dropdown"):   # the first dropdown on screen opened (the themed PopupMenu in the shot)
		var opts: Array = find_children("*", "OptionButton", true, false).filter(func(o): return (o as Control).is_visible_in_tree())
		if not opts.is_empty():
			(opts[0] as OptionButton).show_popup()
		await _frames(4)
	if _arg_value("--zoom", "") == "region":
		_toggle_zoom()
	# --zoom-px=N: N screen px per tile, centred on the player (hud.md Map zoom); --cb: the red-green palette
	var zpx: float = float(_arg_value("--zoom-px", "0"))
	if zpx > 0.0 or _args.has("--cb"):
		_apply_accessibility(true, _args.has("--cb"))
		_refresh()
	if zpx > 0.0:
		var here: Dictionary = GameQuery.here(session)
		if here.has("tile"):
			_map.set_region_zoom(true, Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5))
		_map.zoom_by(zpx / _map.tile_scale())
		await _frames(3)
	# --pan-bench=N: pans the map steadily for N frames at the --zoom-px zoom and prints the frame and map-draw times
	# (a dev probe for the map's framerate; user 2026-11-24: "the framerate is horrible when zoomed in and moving")
	var bench: int = int(_arg_value("--pan-bench", "0"))
	if bench > 0:
		await _frames(30)
		var frames: Array = []
		var draws: Array = []
		var last: int = Time.get_ticks_usec()
		var parts: Dictionary = {}
		var zoom_bench: bool = _args.has("--zoom-bench")   # zoom in and out between the fit and 30 px instead of panning
		for i in bench:
			if zoom_bench:
				_map.zoom_by(1.04 if (i / 90) % 2 == 0 else 1.0 / 1.04, _map.size * 0.5)
			else:
				_map._center += Vector2(0.25, 0.08) * (1.0 if (i / 120) % 2 == 0 else -1.0)
				_map._relayout()
			await get_tree().process_frame
			for k in _map.draw_parts:
				parts[k] = int(parts.get(k, 0)) + int(_map.draw_parts[k])
			var now: int = Time.get_ticks_usec()
			frames.append(now - last)
			draws.append(_map.draw_usec)
			last = now
		frames.sort()
		draws.sort()
		var mean := func(a: Array) -> float: return float(a.reduce(func(x, y): return x + y, 0)) / maxf(1.0, a.size()) / 1000.0
		print("PANBENCH px %.1f known %d frames %d: frame mean %.1f ms p95 %.1f ms max %.1f ms (%.0f fps); map draw mean %.1f ms p95 %.1f ms" % [
			_map.tile_scale(), _known_cache.size(), bench, mean.call(frames), frames[int(frames.size() * 0.95)] / 1000.0,
			frames[-1] / 1000.0, 1000.0 / maxf(0.001, mean.call(frames)), mean.call(draws), draws[int(draws.size() * 0.95)] / 1000.0])
		print("PANBENCH parts (mean ms): ", ", ".join(parts.keys().map(func(k): return "%s %.1f" % [k, float(parts[k]) / bench / 1000.0])))
		get_tree().quit()
		return
	# --turns=N: ends N seasons first (answering events with the first affordable option), printing each End turn wait,
	# so the default path (rating fights on) can be timed; --quit-in-turn quits while the last season is resolving.
	var turns: int = int(_arg_value("--turns", "0"))
	for t in turns:
		await _demo_answer_events(ProjectSettings.globalize_path("user://"), "turns")
		await _demo_wait_cooldown()
		var t0: int = Time.get_ticks_msec()
		_try_end_turn()
		if t == turns - 1 and _args.has("--quit-in-turn"):
			await _frames(30)
			print("TURN %d quitting while it resolves" % (t + 1))
			get_tree().quit()
			return
		await _wait_job()
		print("TURN %d End turn wait %d ms" % [t + 1, Time.get_ticks_msec() - t0])
		await _frames(3)
		await _demo_close_centre()
	var resize: String = _arg_value("--resize-to", "")
	if resize != "":
		var wh: PackedStringArray = resize.split("x")
		get_window().size = Vector2i(int(wh[0]), int(wh[1]))
		for i in 10:
			await get_tree().process_frame
	if _args.has("--tip"):
		_stones.grab_focus()
		await _frames(2)
		await _key(KEY_Q)
		await _key(KEY_ENTER)
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("SCALE window=%s factor=%.3f layout=%s end_turn_font=%d" % [str(get_window().size), get_window().content_scale_factor, str(size), _end_turn.get_theme_font_size("font_size")])
	# --shots=tag:px,tag:px: several zoom states from one launch, saved as <path without .png>-<tag>.png (px 0 = the fit)
	var shots: String = _arg_value("--shots", "")
	if shots != "":
		_apply_accessibility(true, _args.has("--cb"))
		# --alive-at=S: the alive layer runs in the shots, its clock at S seconds (smoke and clouds show; zooms stay
		# instant); --season=N shows season N's snow (0 Xuan .. 3 Dong)
		if _arg_value("--alive-at", "") != "" and _map.alive_layer() != null:
			_map.alive_layer().set_reduced_motion(false)
			_map.alive_layer().set_clock(float(_arg_value("--alive-at", "0")))
		if _arg_value("--place", "") != "":   # --place=CID: a known place's panel open in the shots (by continent id)
			_open_place_by_continent_id(int(_arg_value("--place", "0")))
		if _arg_value("--province", "") != "":   # --province=ID: the province panel open in the shots
			_open_province(int(_arg_value("--province", "0")))
			if _arg_value("--province-tab", "") != "":
				_province.jump_to(str(ProvinceWindow.SECTIONS[clampi(int(_arg_value("--province-tab", "0")), 0, 4)][0]))
		if _arg_value("--map-mode", "") != "":   # --map-mode=development|goods in the shots
			_set_province_mode(_arg_value("--map-mode", ""))
		if _arg_value("--season", "") != "":
			_season_shot = int(_arg_value("--season", "0"))
			_map.set_season(_season_shot)
		for item in shots.split(","):
			var kv: PackedStringArray = item.split(":")
			var px: float = float(kv[1]) if kv.size() > 1 else 0.0
			_map.zoom_fit()
			if px > 0.0:
				var here: Dictionary = GameQuery.here(session)
				if kv.size() > 3:   # tag:px:x:y aims the shot at tile (x, y) instead of the player
					_map.set_region_zoom(true, Vector2(float(kv[2]), float(kv[3])) + Vector2(0.5, 0.5))
				elif here.has("tile"):
					_map.set_region_zoom(true, Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5))
				_map.zoom_by(px / _map.tile_scale())
			_refresh()
			await _frames(4)
			# zoomed in close: wait (up to 10 s) for the streamed near tiles in view to load (MapView near_hi)
			var waited: int = 0
			while _map.hi_probe().active and (int(_map.hi_probe().pending) > 0 or waited < 3) and waited < 600:
				await get_tree().process_frame
				waited += 1
			await _frames(2)
			var al: AliveLayer = _map.alive_layer()
			print("SHOT %s px %.1f weight %.2f streamed %s alive %s" % [kv[0], _map.tile_scale(), _map.near_weight(), str(_map.hi_probe()),
				"off" if al == null else ("running %s smoke %d t %.1f" % [str(al.is_running()), al.smoke_count(), al.clock()])])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path.get_basename() + "-" + kv[0] + ".png"))
		get_tree().quit()
		return
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	get_tree().quit()


func _greybox() -> Dictionary:
	return _cfg.get("greybox", {})


func _bubble_cfg() -> Dictionary:
	return _cfg.get("bubbles", {})


## True for automated / windowed test runs (--demo, --shot-and-quit, --windowed-run):
## isolates all five persistent stores simultaneously (ADR-0011 §5, AC-SL-27).
func _is_test_run() -> bool:
	return _args.has("--demo") or _arg_value("--shot-and-quit", "") != "" or _args.has("--windowed-run")


## Path for the profile-level Codex store: --codex-file wins; test runs stay in-memory (""); real play uses user://codex.json.
func _codex_path() -> String:
	var custom: String = _arg_value("--codex-file", "")
	if custom != "":
		return custom
	if _is_test_run():
		return ""
	return "user://codex.json"


## Resolves the profile-level AchievementStore path for CLI user [param args]:
## `--achievements-file <path>` (or `=<path>`) always wins; missing path after `--achievements-file`
## isolates cleanly to in-memory `""` without touching `user://achievements.json`; test runs stay
## in-memory `""`; real play uses `user://achievements.json` (ADR-0011 §5, AC-AC-05).
static func resolve_achievements_path(args: PackedStringArray) -> String:
	var res: Dictionary = AchievementStore.resolve_path_from_args(args)
	if not bool(res.get("ok", false)):
		printerr("%s; isolating to in-memory achievements store" % str(res.get("error", "--achievements-file: missing file path")))
		return ""
	return str(res.get("path", ""))


## Path for the profile-level AchievementStore for this launch's [member _args].
func _achievements_path() -> String:
	return resolve_achievements_path(_args)


func _new_game(seed_v: int) -> Dictionary:
	var llm := LlmService.new(gd)
	llm.enabled = false
	llm.sync_language(_loc().active_locale())
	var s := GameSession.new(gd, llm, null, _codex_store, _achievement_store)
	var grid := ContinentGrid.from_continent(gd)
	# Test runs (--demo, --shot-and-quit, or --world-cache) reuse the world generated for this seed and these data
	# files: generated once, saved to user://, loaded after (about 35 s saved a launch). --fresh-world regenerates.
	var cache: String = _world_cache_path(seed_v)
	if cache != "" and not _args.has("--fresh-world") and FileAccess.file_exists(cache):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(cache))
		if parsed is Dictionary and (parsed as Dictionary).has("save"):
			var loaded: Dictionary = s.load_dict((parsed as Dictionary).save, true)
			if bool(loaded.get("ok", false)):
				print("World loaded from the test cache %s" % cache)
				return {
					"session": s,
					"llm": llm,
					"result": {
						"ok": true,
						"lines": Array((parsed as Dictionary).get("lines", [])),
						"newly_earned_achievements": Array(loaded.get("newly_earned_achievements", [])),
					},
					"grid": grid,
				}
	var r: Dictionary = s.new_game(seed_v, {"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"})
	if cache != "" and bool(r.get("ok", true)):
		var f := FileAccess.open(cache, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({"save": s.to_dict(false), "lines": r.get("lines", [])}))
			f.close()
			print("World saved to the test cache %s" % cache)
	return {"session": s, "llm": llm, "result": r, "grid": grid}


## Off the main thread (a job): starts a fresh playthrough from GameMenu's New Game spec (carries playthrough_mode).
func _new_game_with_spec(seed_v: int, spec: Dictionary) -> Dictionary:
	var llm := LlmService.new(gd)
	llm.enabled = false
	llm.sync_language(_loc().active_locale())
	var s := GameSession.new(gd, llm, null, _codex_store, _achievement_store)
	var clean: Dictionary = spec.duplicate(true)
	if not clean.has("gender"):
		clean["gender"] = "male"
	var r: Dictionary = s.new_game(seed_v, clean)
	return {"ok": bool(r.get("ok", true)), "session": s, "llm": llm, "result": r}


## True when this run plays without Power Rankings' fights: --ratings-off, or a test run without --ratings-on.
func _ratings_off() -> bool:
	if _args.has("--ratings-off"):
		return true
	var test_run: bool = _args.has("--demo") or _arg_value("--shot-and-quit", "") != ""
	return test_run and not _args.has("--ratings-on")


## The test world cache for [param seed_v]: user://world_cache_<seed>_<data signature>.json, where the signature changes
## whenever a data file under res://assets/data changes; "" outside test runs (a real game always generates).
func _world_cache_path(seed_v: int) -> String:
	if not (_args.has("--demo") or _args.has("--world-cache") or _arg_value("--shot-and-quit", "") != ""):
		return ""
	var sig: int = 0
	var dir := DirAccess.open("res://assets/data")
	if dir == null:
		return ""
	for f in dir.get_files():
		if f.ends_with(".json"):
			sig = hash(str(sig) + f + str(FileAccess.get_modified_time("res://assets/data/" + f)))
	return "user://world_cache_%d_%x_r%d.json" % [seed_v, sig & 0xFFFFFFFF, 0 if _ratings_off() else 1]


func _process(delta: float) -> void:
	_reap_shutdown_jobs(false)
	_process_dim()
	_fill_place_routes()
	tick_gp_banner(delta)
	if not _job.is_done():
		return
	var out: Variant = _job.finish()
	if not (out is Dictionary):
		out = {"ok": false, "lines": [_t("ui.map.the_game_hit_an_error_working_this_out_nothi")], "events": []}
	var kind: String = _job_kind
	_job_kind = ""
	match kind:
		"new_game":
			_on_world_ready(out)
		"end_turn":
			_on_turn_done(out)
		"choose":
			_on_choice_done(out)
		"mercy":
			_on_mercy_done(out)
		"talk":
			_on_talk_done(out)
		"interact":
			_on_interact_done(out)
		"window":
			_on_window_action_done(out)
		"barter_appraise":
			_on_barter_appraise_done(out)
		"save":
			_on_save_done(out)
		"load":
			_on_load_done(out)
		"start_new_game":
			_on_start_new_game_done(out)
		"commit_perk":
			_on_commit_perk_done(out)
		"way_pick_glimpse":
			_on_way_pick_glimpse_done(out)
		"event_preview":
			_on_event_preview_done(out)
		"multi_run":
			_on_multi_run_done(out)


func _on_world_ready(out: Dictionary) -> void:
	if OS.is_debug_build() and (DisplayServer.get_name() == "headless" or _args.has("--demo") or int(_arg_value("--pan-bench", "0")) > 0 or _args.has("--bench")):
		print("World ready in %d ms" % (Time.get_ticks_msec() - _world_start_msec))
	session = out.session
	_llm = out.get("llm", null) as LlmService
	if _llm != null:
		_llm.sync_language(_loc().active_locale())
	turn = TurnController.new(session)
	turn.loc = _loc()
	_autosave_seasons_since = 0
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	var grid: ContinentGrid = out.grid
	if grid.errors.is_empty():
		_update_map_safe_margins()
		_map.setup(grid, _greybox(), float(_bubble_cfg().get("region_zoom", 4.0)))
	_loading.visible = false
	_refresh()
	_audio.set_ambience("map_default")
	_sync_music_context()
	_end_turn.grab_focus()
	_season_earned_achievements.clear()
	consume_newly_earned_achievements(Dictionary(out.get("result", {})))
	var shot: String = _arg_value("--shot-and-quit", "")
	if not _open_perk_picker_if_pending(false) and not _open_way_glimpse_if_pending(false):
		var init_lines: Array = _append_season_achievement_echo(Array(out.result.get("lines", [])))
		_centre_summary(_t("ui.map.a_new_life"), init_lines)
	if shot != "":
		_shot_and_quit.call_deferred(shot)


# --- Layout ----------------------------------------------------------------------------------------------------------

func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _greybox_theme()   # replaced by the Rosewood theme in _ready once ui_hud.json is loaded
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.place_clicked.connect(_on_place_clicked)
	_map.province_clicked.connect(_open_province)
	_map.bubble_pressed.connect(_on_bubble_pressed)
	_map.great_project_emblem_clicked.connect(_on_great_project_emblem_clicked)
	_map.great_project_tooltip_requested.connect(_on_map_tooltip_requested)
	_map.zoom_changed.connect(func(_r: bool): _refresh())
	add_child(_map)

	# Z1 top bar (hud.md Layout Zones, Z1; art bible 7.13): one carved strip; the resources from the left in brass
	# sockets with brass dividers between them; the date cartouche, wiki and menu on the right; the alert row hangs
	# below the bar. Art and sizes are applied by _apply_topbar once ui_hud.json is loaded.
	_z1.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_z1.offset_left = 16
	_z1.offset_right = -16
	_z1.offset_top = BAR_TOP
	_z1.offset_bottom = BAR_TOP + _bar_h
	_z1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_z1)
	_zones.append(_z1)
	_strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_strip.stretch_mode = TextureRect.STRETCH_TILE
	_strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_z1.add_child(_strip)
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 12
	bar.offset_right = -8
	bar.add_theme_constant_override("separation", 6)
	_z1.add_child(bar)
	# One left-anchored group: the contextual sect box is last, so its appearing never moves the others.
	_z1_boxes.add_theme_constant_override("separation", 6)
	var first := true
	for pair in [[_stones, _tip_stones], [_box_life, _tip_lifespan], [_box_cult, _tip_cultivation],
			[_box_power, _tip_power], [_box_renown, _tip_renown], [_box_sect, _tip_sect]]:
		var box: ResourceBox = pair[0]
		if not first:
			var dv := TextureRect.new()
			dv.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dividers.append(dv)
			_z1_boxes.add_child(dv)
			if box == _box_sect:
				_sect_divider = dv
		first = false
		TooltipLayer.set_tip(box, pair[1])
		_z1_boxes.add_child(box)
	for pair in [[_box_life, "lifespan"], [_box_cult, "cultivation"], [_box_renown, "fate"]]:
		# the character sheet (several boxes share it: intended), each at its own section (character-sheet.md)
		(pair[0] as ResourceBox).pressed.connect(_open_window.bind("character", "", pair[1], pair[0]))
	_stones.pressed.connect(_open_window.bind("inventory", "", "", _stones))   # hud.md element 2: click opens the inventory
	_box_power.pressed.connect(_open_window.bind("rankings", "", "", _box_power))   # hud.md element 33: click opens rankings
	_box_sect.pressed.connect(_open_window.bind("sect", "", "", _box_sect))   # hud.md element 35: click opens the sect window
	bar.add_child(_z1_boxes)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	# Element 3: the date cartouche hangs below the strip, holding the season's medallion and the season and year.
	_cartouche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cartouche.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_cartouche.custom_minimum_size = Vector2(170, 64)
	var date_row := HBoxContainer.new()
	date_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	date_row.offset_left = 22
	date_row.offset_right = -22
	date_row.offset_bottom = -8
	date_row.alignment = BoxContainer.ALIGNMENT_CENTER
	date_row.add_theme_constant_override("separation", 6)
	date_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_season_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_season_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_season_icon.custom_minimum_size = Vector2(28, 28)
	_season_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_season_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	date_row.add_child(_season_icon)
	TooltipLayer.set_tip(_season, _tip_season)
	date_row.add_child(_season)
	_cartouche.add_child(date_row)
	bar.add_child(_cartouche)
	var cgap := Control.new()
	cgap.custom_minimum_size = Vector2(6, 0)
	cgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(cgap)
	for t in [[_t("ui.map.wiki_f1_terms_traits_realms_elements_ties"), "wiki"], [_t("ui.map.game_menu_esc_save_load_settings_quit"), "menu"]]:
		var b := _make_topbar_icon_button(t[1], t[0])
		if t[1] == "menu":
			b.pressed.connect(func(): _open_menu("menu", b))
			_menu_button = b
		else:
			b.pressed.connect(func(): _open_wiki(""))
		bar.add_child(b)
		if t[1] == "wiki":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(3, 0)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_child(gap)
	# Element 1 (Z1a): the alert row, below Z1, centred between Z6 and Z2; visible on map and full screens.
	_alert_row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_alert_row.z_index = 35
	_alert_row.visible = false
	_alert_row.alert_activated.connect(_on_alert_activated)
	_alert_row.alert_snoozed.connect(_on_alert_snoozed)
	add_child(_alert_row)

	var note := Label.new()
	note.name = "GreyboxNote"
	# Discreet compact developer tag tucked strictly above the Z3 portrait frame so it never overlaps map labels.
	note.text = _t("ui.map.dev_ratings_off") if _ratings_off() else ""
	note.visible = note.text != ""
	note.clip_text = false
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", Color(0.91, 0.84, 0.70, 0.82))
	note.add_theme_color_override("font_shadow_color", Color(0.06, 0.04, 0.02, 0.78))
	note.add_theme_constant_override("shadow_offset_x", 1)
	note.add_theme_constant_override("shadow_offset_y", 1)
	note.add_theme_font_size_override("font_size", 10)
	var note_sb := StyleBoxFlat.new()
	note_sb.bg_color = Color(0.10, 0.06, 0.04, 0.72)
	note_sb.border_color = Color(0.66, 0.52, 0.27, 0.44)
	note_sb.set_border_width_all(1)
	note_sb.set_corner_radius_all(3)
	note_sb.content_margin_left = 6
	note_sb.content_margin_right = 6
	note_sb.content_margin_top = 2
	note_sb.content_margin_bottom = 2
	note.add_theme_stylebox_override(&"normal", note_sb)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note.offset_left = 16
	note.offset_right = 112
	note.offset_top = -131
	note.offset_bottom = -114
	add_child(note)

	# Z2 window buttons (full rail >= 1500px; compact 2-column carved brass-medallion icon rail < 1500px)
	var z2 := GridContainer.new()
	z2.columns = 1
	z2.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	z2.offset_left = -236
	z2.offset_right = -16
	z2.offset_top = BAR_TOP + _bar_h + 18   # clear of the hanging date cartouche
	z2.add_theme_constant_override("h_separation", 4)
	z2.add_theme_constant_override("v_separation", 4)
	add_child(z2)
	_zones.append(z2)
	_sheet_button.text = _t("ui.map.character") + " (C)"
	_sheet_button.pressed.connect(_open_sheet)
	z2.add_child(_sheet_button)
	_win_buttons["character"] = _sheet_button
	_z2_box = z2   # the other window buttons come from ui_windows.json once it is loaded (_setup_windows)
	_outliner.person_requested.connect(func(id: String): _open_person(id, _end_turn))
	_outliner.place_requested.connect(_on_outliner_place)
	_outliner.abode_requested.connect(func(): _open_full("abode"))
	_outliner.event_requested.connect(_show_event)
	_outliner.quest_requested.connect(func(id: String): _open_window("quests", id, "journal", _end_turn))
	_outliner.story_requested.connect(func(id: String): _open_window("quests", id, "stories", _end_turn))
	_outliner.companion_requested.connect(func(ckind: String, cid: String):
		_open_window("beasts", cid, "beasts" if ckind == "beast" else "insects", _end_turn))
	_outliner.unpin_requested.connect(_on_pin.bind(false))
	_outliner.toggled.connect(func(on: bool):
		if _settings != null:
			_settings.set_value("outliner_open", on)
		_layout_right_rail.call_deferred())

	# Z3 portrait cluster: carved Rosewood & Brass double frame with hover highlight.
	_z3.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_z3.offset_left = 16
	_z3.offset_bottom = -16
	_z3.offset_top = -112
	_z3.offset_right = 112   # the portrait only: realm, cultivation and lifespan moved to Z1 (2026-11-23)
	var z3_frame := StyleBoxFlat.new()
	z3_frame.bg_color = Color("#2A1A12")
	z3_frame.border_color = Color("#C9A25A")
	z3_frame.set_border_width_all(2)
	z3_frame.set_corner_radius_all(4)
	z3_frame.set_content_margin_all(4)
	z3_frame.shadow_color = Color(0.05, 0.03, 0.02, 0.55)
	z3_frame.shadow_size = 6
	_z3.add_theme_stylebox_override(&"panel", z3_frame)
	add_child(_z3)
	_zones.append(_z3)
	var row := HBoxContainer.new()
	_z3.add_child(row)
	# Element 7: the portrait is a button; a click (or Enter / gamepad A on it) opens the character sheet.
	_portrait.custom_minimum_size = Vector2(80, 80)
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	TooltipLayer.set_tip(_portrait, _t("ui.map.your_character_click_to_open_the_sheet_c"))
	var face := StyleBoxFlat.new()
	face.bg_color = Color("#1A100B")
	face.border_color = Color("#8C6A36")
	face.set_border_width_all(1)
	face.set_corner_radius_all(2)
	face.set_content_margin_all(2)
	_portrait.add_theme_stylebox_override(&"normal", face)
	var face_hover := face.duplicate() as StyleBoxFlat
	face_hover.bg_color = Color("#342116")
	face_hover.border_color = Color("#F6DC8A")
	face_hover.set_border_width_all(2)
	_portrait.add_theme_stylebox_override(&"hover", face_hover)
	_portrait.add_theme_stylebox_override(&"focus", face_hover)
	var face_pressed := face_hover.duplicate() as StyleBoxFlat
	face_pressed.bg_color = Color("#24150E")
	_portrait.add_theme_stylebox_override(&"pressed", face_pressed)
	_portrait.pressed.connect(_open_sheet_from.bind(_portrait))
	row.add_child(_portrait)

	# Z4 map modes (anchored & positioned responsively by _layout_bottom_toolbar so it never collides with Z5 at 720p)
	_z4.anchor_left = 0.0
	_z4.anchor_right = 0.0
	_z4.anchor_top = 1.0
	_z4.anchor_bottom = 1.0
	_z4.offset_bottom = -16
	_z4.offset_top = -54
	_z4.add_theme_constant_override("separation", 4)
	add_child(_z4)
	_zones.append(_z4)
	var modes := ButtonGroup.new()   # one map mode at a time
	_mode_buttons = {}
	for m in [["Terrain", true, ""], ["Sect", false, ""], ["Qi", false, ""], ["Prices", false, ""],
			["Development", true, "development"], ["Goods", true, "goods"]]:
		var b := Button.new()
		b.text = _t_dyn(m[0])
		b.toggle_mode = true
		b.button_pressed = m[0] == "Terrain"
		b.disabled = not m[1]
		b.visible = m[1] or _args.has("--show-unbuilt")   # unbuilt map modes are hidden in play (weak-point review)
		_style_z4_button(b, true)
		if m[1]:
			b.button_group = modes
			var mode: String = m[2]
			_mode_buttons[mode] = b
			_mode_btn_raw[mode] = str(m[0])
			b.pressed.connect(func(): _set_province_mode(mode))
		var tip_text: String = _t("ui.map.not_in_greybox")
		match m[0]:
			"Terrain":
				tip_text = _t("ui.map.mode_tip.terrain")
			"Development":
				tip_text = _t("ui.map.mode_tip.development")
			"Goods":
				tip_text = _t("ui.map.mode_tip.goods")
		TooltipLayer.set_tip(b, tip_text)
		_z4.add_child(b)
	_zoom_button.text = _t("ui.map.region_view")
	_style_z4_button(_zoom_button, false)
	TooltipLayer.set_tip(_zoom_button, _t("ui.map.zoom_in_around_you_to_see_what_you_can_do_ne"))
	_zoom_button.pressed.connect(_toggle_zoom)
	_z4.add_child(_zoom_button)
	# the zoom buttons (hud.md Z4; Map zoom and the political map): +, − about the centre, and the fit
	for zb in [["−", _t("ui.map.zoom_out_or_the_wheel"), func(): _map.zoom_by(1.0 / float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))), ""],
			["+", _t("ui.map.zoom_in_or_the_wheel"), func(): _map.zoom_by(float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))), ""],
			["", _t("ui.map.the_whole_continent_0"), func(): _map.zoom_fit(), "res://assets/icons/ui/zoom_fit.png"]]:
		var b := Button.new()
		b.text = zb[0]
		var icon_p: String = str(zb[3])
		if icon_p != "" and ResourceLoader.exists(icon_p):
			b.icon = load(icon_p) as Texture2D
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.custom_minimum_size = Vector2(30, 30)
		elif b.text == "":
			b.text = "0"
		b.accessibility_name = zb[1]
		_style_z4_button(b, false)
		TooltipLayer.set_tip(b, zb[1])
		b.pressed.connect(zb[2])
		_z4.add_child(b)
	# element 13's Borders toggle: region and province lines on the painted map, a player setting for all saves (it stays
	# its own button when the compact layout folds the map modes)
	_borders_button.text = _t("ui.map.borders")
	_borders_button.toggle_mode = true
	_borders_button.button_pressed = true
	_style_z4_button(_borders_button, true)
	TooltipLayer.set_tip(_borders_button, _t("ui.map.region_and_province_borders_on_the_map_a_set"))
	_borders_button.toggled.connect(func(on: bool): if _settings != null: _settings.set_value("borders", on))
	_z4.add_child(_borders_button)
	# the Names toggle (user 2026-11-24): every village's name on the map; off, a village is named only on hover
	_names_button.text = _t("ui.map.names")
	_names_button.toggle_mode = true
	_style_z4_button(_names_button, true)
	TooltipLayer.set_tip(_names_button, _t("ui.map.show_every_village_s_name_on_the_map_off_a_v"))
	_names_button.toggled.connect(func(on: bool): _map.set_all_names(on))
	_z4.add_child(_names_button)

	# Compact Rosewood & Brass map-mode legend micro-pill positioned just above Z4 (development / goods modes only).
	_mode_legend.name = "MapModeLegend"
	_mode_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_legend.anchor_left = 0.0
	_mode_legend.anchor_right = 0.0
	_mode_legend.anchor_top = 1.0
	_mode_legend.anchor_bottom = 1.0
	_mode_legend.visible = false
	var legend_sb := StyleBoxFlat.new()
	legend_sb.bg_color = Color("#1F130C", 0.92)
	legend_sb.border_color = Color("#B68F48", 0.88)
	legend_sb.set_border_width_all(1)
	legend_sb.set_corner_radius_all(4)
	legend_sb.content_margin_left = 10
	legend_sb.content_margin_right = 10
	legend_sb.content_margin_top = 3
	legend_sb.content_margin_bottom = 3
	legend_sb.shadow_color = Color(0.05, 0.03, 0.02, 0.48)
	legend_sb.shadow_size = 4
	_mode_legend.add_theme_stylebox_override(&"panel", legend_sb)
	add_child(_mode_legend)

	# Bottom-centre HUD ToastStack anchored above Z4 (hud.md:263, 731, 747; AC-AC-20).
	_toast_stack.anchor_left = 0.0
	_toast_stack.anchor_right = 0.0
	_toast_stack.anchor_top = 1.0
	_toast_stack.anchor_bottom = 1.0
	_toast_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_stack.z_index = 45
	add_child(_toast_stack)

	# 1-line inline Onboarding Hint footer anchored above Z4 (guidance-layer.md Rule 10, AC-GL-25).
	_hint_banner.anchor_left = 0.0
	_hint_banner.anchor_right = 0.0
	_hint_banner.anchor_top = 1.0
	_hint_banner.anchor_bottom = 1.0
	_hint_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_banner.z_index = 44
	_hint_banner.visible = false
	_hint_banner.wiki_requested.connect(func(target: String): _open_wiki(target.trim_prefix("wiki:")))
	_hint_banner.hint_dismissed.connect(_on_hint_dismissed)
	add_child(_hint_banner)

	# Non-blocking Great Project news banner above Z4 (4.5 s hover-pausable, AccessKit LIVE_POLITE; AC-HUD-GP-05).
	_build_gp_news_banner()

	# Z5 the season turn (carved rosewood & brass corner trim, sleek focus dropdown, bevelled cinnabar seal button)
	_z5.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_z5.offset_right = -16
	_z5.offset_bottom = -16
	_z5.offset_left = -336
	_z5.offset_top = -124
	_z5.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_z5.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_z5)
	_zones.append(_z5)
	var turn_box := VBoxContainer.new()
	turn_box.add_theme_constant_override("separation", 6)
	_z5.add_child(turn_box)
	var focus_row := HBoxContainer.new()
	focus_row.name = "Z5FocusRow"
	focus_row.add_theme_constant_override("separation", 6)
	turn_box.add_child(focus_row)
	TooltipLayer.set_tip(_focus, _t("ui.map.season_focus_opens_the_focus_comparison"))
	_focus.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_focus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_focus.pressed.connect(func(): _open_comparison(turn.focus, turn.destination_id))
	focus_row.add_child(_focus)
	_reminder_pip.name = "Z5ReminderPip"
	_reminder_pip.visible = false
	_reminder_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rpip_sb := StyleBoxFlat.new()
	rpip_sb.bg_color = Color("#2D2114")
	rpip_sb.border_color = Color("#C9A25A")
	rpip_sb.set_border_width_all(1)
	rpip_sb.set_corner_radius_all(10)
	rpip_sb.content_margin_left = 7
	rpip_sb.content_margin_right = 7
	rpip_sb.content_margin_top = 2
	rpip_sb.content_margin_bottom = 2
	_reminder_pip.add_theme_stylebox_override(&"panel", rpip_sb)
	_reminder_pip_lbl.name = "Z5ReminderPipLabel"
	_reminder_pip_lbl.add_theme_font_size_override("font_size", 11)
	_reminder_pip_lbl.add_theme_color_override("font_color", Color("#F4E5C0"))
	_reminder_pip.add_child(_reminder_pip_lbl)
	focus_row.add_child(_reminder_pip)
	_end_turn.custom_minimum_size = Vector2(296, 48)
	_end_turn.theme_type_variation = &"CommitButton"   # the cinnabar seal: committing the season (art bible Section 4)
	_end_turn.pressed.connect(_try_end_turn)
	turn_box.add_child(_end_turn)
	_turn_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_turn_note.custom_minimum_size = Vector2(296, 0)
	_turn_note.add_theme_font_size_override("font_size", 11)
	_turn_note.add_theme_color_override("font_color", Color("#D8C6A0", 0.88))
	_turn_note.visible = false
	turn_box.add_child(_turn_note)

	# Z5 Active Phù Bảo Sealing Progress Strip (design/ux/talisman-screen.md §5.2, AC-2)
	_sealing_strip.name = "Z5SealingProgressStrip"
	_sealing_strip.add_theme_constant_override("separation", 4)
	_sealing_strip.visible = false
	turn_box.add_child(_sealing_strip)
	_sealing_label.name = "Z5SealingLabel"
	_sealing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sealing_label.custom_minimum_size = Vector2(296, 0)
	_sealing_label.add_theme_font_size_override("font_size", 14)
	_sealing_label.add_theme_color_override("font_color", Color("#E8D9B5"))
	_sealing_strip.add_child(_sealing_label)
	_sealing_bar.name = "Z5SealingBar"
	_sealing_bar.custom_minimum_size = Vector2(296, 16)
	_sealing_strip.add_child(_sealing_bar)
	var seal_btns := HFlowContainer.new()
	seal_btns.add_theme_constant_override("h_separation", 6)
	seal_btns.add_theme_constant_override("v_separation", 4)
	_sealing_strip.add_child(seal_btns)
	_sealing_stop_btn.name = "Z5SealingStopBtn"
	_sealing_stop_btn.text = _t("ui.map.stop_esc")
	_sealing_stop_btn.custom_minimum_size = Vector2(88, 36)
	_sealing_stop_btn.pressed.connect(func():
		if session != null and not _busy():
			session.multi_latch_stop()
			_refresh_turn_button())
	TooltipLayer.set_tip(_sealing_stop_btn, _t("ui.map.latch_stop_so_sealing_pauses_at_the_next_sea"))
	seal_btns.add_child(_sealing_stop_btn)
	_sealing_step_btn.name = "Z5SealingStepBtn"
	_sealing_step_btn.text = _t("ui.map.advance_season")
	_sealing_step_btn.custom_minimum_size = Vector2(120, 36)
	_sealing_step_btn.pressed.connect(func():
		if session != null and not _busy():
			var sj_now: Variant = GameQuery.sealing_job(session)
			if sj_now is Dictionary and bool((sj_now as Dictionary).get("paused", false)):
				_on_window_action("talismans", "multi_continue", [])
			else:
				_on_window_action("talismans", "multi_step", []))
	TooltipLayer.set_tip(_sealing_step_btn, _t("ui.map.advance_one_season_of_the_active_talisman_tr"))
	seal_btns.add_child(_sealing_step_btn)
	_sealing_inspect_btn.name = "Z5SealingInspectBtn"
	_sealing_inspect_btn.text = _t("ui.map.inspect")
	_sealing_inspect_btn.custom_minimum_size = Vector2(84, 36)
	_sealing_inspect_btn.pressed.connect(func(): _open_full("talismans", "tab:2|return:map"))
	TooltipLayer.set_tip(_sealing_inspect_btn, _t("ui.map.open_the_talisman_workshop_seal_tab_to_inspe"))
	seal_btns.add_child(_sealing_inspect_btn)
	_sealing_cancel_btn.name = "Z5SealingCancelBtn"
	_sealing_cancel_btn.text = _t("ui.map.cancel_sealing")
	_sealing_cancel_btn.custom_minimum_size = Vector2(120, 36)
	_sealing_cancel_btn.pressed.connect(func():
		if session == null or _busy():
			return
		if not _sealing_cancel_armed:
			_sealing_cancel_armed = true
			_refresh_turn_button()
		else:
			_sealing_cancel_armed = false
			_on_window_action("talismans", "cancel_sealing_job", [{"enforce_look_only": true}]))
	TooltipLayer.set_tip(_sealing_cancel_btn, _t("ui.map.confirm_in_place_cancels_the_active_sealing"))
	seal_btns.add_child(_sealing_cancel_btn)

	# Z5 Active Multi-Season Progress Strip (ClosedDoor / RetreatUntilRipe; guidance-layer.md Rule 7, AC-GL-26)
	_multi_strip.name = "Z5MultiSeasonStrip"
	_multi_strip.add_theme_constant_override("separation", 4)
	_multi_strip.visible = false
	turn_box.add_child(_multi_strip)
	_multi_label.name = "Z5MultiLabel"
	_multi_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_multi_label.custom_minimum_size = Vector2(296, 0)
	_multi_label.add_theme_font_size_override("font_size", 13)
	_multi_label.add_theme_color_override("font_color", Color("#E8D9B5"))
	_multi_strip.add_child(_multi_label)
	_multi_bar.name = "Z5MultiBar"
	_multi_bar.custom_minimum_size = Vector2(296, 14)
	_multi_strip.add_child(_multi_bar)
	var multi_btns := HFlowContainer.new()
	multi_btns.add_theme_constant_override("h_separation", 6)
	multi_btns.add_theme_constant_override("v_separation", 4)
	_multi_strip.add_child(multi_btns)
	_multi_stop_btn.name = "Z5MultiStopBtn"
	_multi_stop_btn.text = _t("ui.map.stop_esc")
	_multi_stop_btn.custom_minimum_size = Vector2(88, 34)
	_multi_stop_btn.pressed.connect(_latch_multi_stop)
	TooltipLayer.set_tip(_multi_stop_btn, _t("ui.map.latch_stop_so_seclusion_pauses_cleanly_at_th"))
	multi_btns.add_child(_multi_stop_btn)
	_multi_step_btn.name = "Z5MultiStepBtn"
	_multi_step_btn.text = _t("ui.map.advance_season")
	_multi_step_btn.custom_minimum_size = Vector2(116, 34)
	_multi_step_btn.pressed.connect(_step_or_continue_multi)
	TooltipLayer.set_tip(_multi_step_btn, _t("ui.map.advance_or_resume_the_active_multi_season_se"))
	multi_btns.add_child(_multi_step_btn)
	_multi_end_btn.name = "Z5MultiEndBtn"
	_multi_end_btn.text = _t("ui.map.end_seclusion")
	_multi_end_btn.custom_minimum_size = Vector2(96, 34)
	_multi_end_btn.pressed.connect(_end_multi_early)
	TooltipLayer.set_tip(_multi_end_btn, _t("ui.map.end_this_multi_season_run_now_and_view_the_s"))
	multi_btns.add_child(_multi_end_btn)

	# Z6 panel
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.anchor_right = 0.33
	_panel.offset_left = 16
	_panel.offset_top = 80
	_panel.offset_bottom = -132
	add_child(_panel)
	_province.mortals_per_unit = float(_greybox().get("mortals_per_unit", 1000.0))   # population as people (2026-11-24)
	# one character window for everyone (2026-11-24): a person opens the character sheet about them (_open_person)
	_win.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_win.anchor_right = 0.33
	_win.offset_left = 16
	_win.offset_top = 80
	_win.offset_bottom = -132
	add_child(_win)
	_win.register(CharacterWindow.new())
	_win.register(InventoryWindow.new())
	_win.register(RelationshipsWindow.new())
	_win.register(RankingsWindow.new())
	_win.register(SectWindow.new())
	_win.register(_province)   # the province window (branch provinces-v2, moved into the host 2026-11-24)
	if _province.has_signal("open_abode_monument_requested"):
		_province.connect("open_abode_monument_requested", _jump_to_abode_monument)
	if _province.has_signal("great_project_camera_jump"):
		_province.connect("great_project_camera_jump", _on_great_project_camera_jump)
	if _province.has_signal("works_wing_toggled"):
		_province.connect("works_wing_toggled", func(_is_open: bool): _position_alert_row.call_deferred())
	_win.register(WikiWindow.new())
	_win.register(CodexWindow.new())   # design/gdd/codex-karmic-carryover.md (10-book ink-wash Thiên Thư, hotkey X)
	_win.register(_QuestsWindow.new())   # Template Quests (#31) + Event Engine Stories (#23), hotkey J
	_win.register(_NewsWindow.new())     # World News (AC-EV-36) + Uncovered Chronicles (AC-WG-56), hotkey N
	_beasts_win = _BeastsWindowScene.instantiate() as GameWindow
	if _beasts_win == null:
		_beasts_win = _BeastsWindow.new()
	_win.register(_beasts_win)           # Companions: Spirit Beasts & Insect Colonies (m1-sb-009), hotkey B
	_market_win = MarketWindow.new()
	_win.register(_market_win)           # Two-Tier Market, Vạn Bảo Lâu Pavilion, Auctions & Claim Box (m1-mk-009)
	_barter_win = BarterWindow.new()
	_win.register(_barter_win)           # Direct NPC Barter Tier-1 & Tier-2 Tray (m1-mk-010)
	_economy_win = EconomyWindow.new()
	_win.register(_economy_win)          # World & Regional Economy Ledger (Trade Goods & Markets), hotkey E
	_beasts_win.connect("material_picker_requested", _on_beasts_material_picker_requested)
	_beasts_win.connect("natal_decision_requested", _on_beasts_natal_decision_requested)
	_beasts_win.connect("pin_requested", _on_pin)
	_beasts_win.connect("toast_requested", _toast_or_note)
	# (a "provinces" window kind is the province panel on branch provinces-v2, another session: register it here)
	_win.reader = _read_window
	_win.is_locked = _has_blocking_event
	_win.is_busy = _busy
	_win.action_requested.connect(_on_window_action)
	_win.setting_changed.connect(_on_window_setting_changed)
	_win.unknown_requested.connect(_on_unknown_window)
	_win.navigating_away.connect(_on_window_navigating_away)
	_win.shown.connect(_on_window_shown)
	_win.closed.connect(_on_window_closed)
	_win.visibility_changed.connect(_on_window_visibility)
	_panel.visibility_changed.connect(_on_panel_visibility)
	_panel.closed.connect(_hide_legacy_people_list)
	_panel.person_requested.connect(func(pid: String): _open_person(pid, _end_turn))
	_panel.practice_fight_requested.connect(_open_practice_fight)
	_panel.pin_toggled.connect(_on_pin)
	_panel.link_activated.connect(func(kind: String, target_id: String):
		if kind == "sect" and target_id != "":
			_open_window("sect", target_id, "", _end_turn)
		elif kind == "place" and target_id != "":
			_open_place_details(target_id))
	_places.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_places.anchor_right = 0.33
	_places.offset_left = 16
	_places.offset_top = 80
	_places.offset_bottom = -132
	add_child(_places)
	_places.place_selected.connect(_on_places_selected)
	_places.travel_requested.connect(func(id: String): _open_comparison(TurnController.FOCUS_TRAVEL, id))
	_places.details_requested.connect(_open_place_details)
	_places.action_requested.connect(func(kind: String): _on_bubble_pressed(kind, _here_id()))
	_places.great_project_requested.connect(_on_great_project_emblem_clicked)
	_places.closed.connect(func(): _refresh())

	# Z7 centre windows, over a dim of the map (HUD States: Event card, the map dims by about 30 %)
	_dim.name = "CentreDim"
	_dim.color = Color(0, 0, 0, 0.3)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	add_child(_dim)
	var centre_box := CenterContainer.new()
	centre_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre_box)
	centre_box.add_child(_centre)
	centre_box.add_child(_comparison)
	centre_box.add_child(_mat_picker)
	_mat_picker.connect("committed", _on_material_picker_committed)
	_mat_picker.connect("cancelled", _on_material_picker_cancelled)
	centre_box.add_child(_perk_picker)
	_perk_picker.perk_confirmed.connect(_on_perk_confirmed)
	_perk_picker.menu_requested.connect(func():
		var cur_f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		_open_menu("menu", cur_f if (cur_f != null and _perk_picker.is_ancestor_of(cur_f)) else _menu_button))
	centre_box.add_child(_way_glimpse_modal)
	_way_glimpse_modal.way_chosen.connect(_on_way_glimpse_chosen)
	_way_glimpse_modal.menu_requested.connect(func():
		var cur_f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		_open_menu("menu", cur_f if (cur_f != null and _way_glimpse_modal.is_ancestor_of(cur_f)) else _menu_button))
	_z7_modal_holder = CenterContainer.new()
	_z7_modal_holder.name = "CompanionZ7ModalHolder"
	_z7_modal_holder.visible = false
	_z7_modal_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre_box.add_child(_z7_modal_holder)
	_comparison.confirmed.connect(_on_comparison_confirmed)
	_comparison.cancelled.connect(_on_comparison_closed)
	_comparison.utility_talisman_toggled.connect(_on_travel_talisman_toggled)
	_centre.closed.connect(_on_centre_closed)
	_centre.option_chosen.connect(_on_option_chosen)
	_centre.mercy_chosen.connect(_on_mercy_chosen)

	# Loading overlay
	_loading.name = "LoadingCover"
	_loading.color = Color(0.05, 0.06, 0.08, 0.92)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_loading)
	_loading_label.set_anchors_preset(Control.PRESET_CENTER)
	_loading_label.add_theme_font_size_override("font_size", 24)
	_loading.add_child(_loading_label)

	# Full screens (hud.md Layout Zones): below Z1, over the map and the other zones; the fight and menu sit above
	_full.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full.offset_top = BAR_TOP + _bar_h + 20   # below the hanging date cartouche
	_full.offset_left = 16
	_full.offset_right = -16
	_full.offset_bottom = -16
	add_child(_full)
	_abode_screen = AbodeScreen.new()
	_abode_screen.manual_sow_evaluator = _evaluate_manual_sow
	_full.register(_abode_screen)
	_full.register(_dao_do_screen)
	_full.register(_tribulation_screen)
	_full.register(_succession_screen)
	_full.register(_refining_screen)
	_refining_screen.preview_reader = func(cfg: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.refining_preview(session, cfg)
	_refining_screen.autofill_reader = func(cfg: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.refining_autofill(session, cfg)
	_refining_screen.back_requested.connect(_on_refining_back)
	_refining_screen.wiki_requested.connect(func(k: String): _open_wiki(k))
	_full.register(_talisman_screen)
	_auction_screen = AuctionHouse.new()
	_full.register(_auction_screen)      # Periodic Auction House Full-Screen Bidding Floor (m1-mk-010)
	_full.setting_changed.connect(_on_window_setting_changed)
	_talisman_screen.preview_reader = func(req: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.talisman_preview(session, req)
	_talisman_screen.seal_preview_reader = func(req: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.phu_bao_seal_preview(session, req)
	_talisman_screen.focus_selected.connect(_on_talisman_focus_selected)
	_talisman_screen.back_requested.connect(_on_talisman_back)
	_talisman_screen.wiki_requested.connect(func(k: String): _open_wiki(k))
	if not InputMap.has_action(&"ui_open_refining"):
		InputMap.add_action(&"ui_open_refining")
		var ev_ref := InputEventKey.new()
		ev_ref.physical_keycode = KEY_F
		InputMap.action_add_event(&"ui_open_refining", ev_ref)
	if not InputMap.has_action(&"ui_open_beasts"):
		InputMap.add_action(&"ui_open_beasts")
		var ev_beasts := InputEventKey.new()
		ev_beasts.physical_keycode = KEY_B
		InputMap.action_add_event(&"ui_open_beasts", ev_beasts)
	if not InputMap.has_action(&"ui_open_economy"):
		InputMap.add_action(&"ui_open_economy")
		var ev_econ := InputEventKey.new()
		ev_econ.physical_keycode = KEY_E
		InputMap.action_add_event(&"ui_open_economy", ev_econ)
	_tribulation_screen.confirm_cancelled.connect(_close_full)
	_tribulation_screen.watch_fight_requested.connect(_on_tribulation_watch_fight)
	_tribulation_screen.continue_requested.connect(_on_tribulation_continue)
	_dao_do_screen.node_reader = func(id: int, pending: Array) -> Dictionary: return {} if _busy() else GameQuery.dao_do_node(session, id, pending)
	_dao_do_screen.plan_summary_reader = func(pending: Array) -> Array: return [] if (_busy() or session == null) else GameQuery.dao_do_plan_summary(session, pending)
	_dao_do_screen.side_trees_reader = func() -> Dictionary: return {} if (_busy() or session == null) else GameQuery.side_trees(session)
	_dao_do_screen.ways_reader = func() -> Dictionary: return {} if (_busy() or session == null) else GameQuery.dao_ways(session)
	_dao_do_screen.mastery_reader = func(cid: int, pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary: return {} if (_busy() or session == null) else GameQuery.dao_do_cluster_mastery(session, cid, pending_nodes, pending_masteries, _loc())
	_dao_do_screen.on_canvas_hover = func() -> void:
		if _tips != null and _tips.is_open() and not _tips.chain.is_locked():
			_tips.close_all()
	_dao_do_screen.tab_changed.connect(func(_t: String): _refresh_onboarding_hint())
	_full.reader = _read_window
	_full.is_locked = _has_blocking_event
	_full.is_busy = _busy
	_full.back_requested.connect(_close_full)
	_full.action_requested.connect(_on_window_action)
	_full.open_requested.connect(_on_full_open)
	_full.visibility_changed.connect(_sync_toast_deferral)
	_full.visibility_changed.connect(_sync_music_context)
	add_child(_fight)   # configured in _ready once ui_hud.json is loaded
	_fight.visibility_changed.connect(_sync_toast_deferral)
	_fight.visibility_changed.connect(_sync_music_context)
	_audio.name = "AudioManager"
	add_child(_audio)
	_fight.fight_prep_changed.connect(_on_fight_prep_changed)
	_fight.closed.connect(func():
		if _return_to_tribulation:
			_return_to_tribulation = false
			if _full.visible and _tribulation_screen.visible:
				var fctl: Control = _tribulation_screen.first_focus()
				if fctl != null:
					_tribulation_screen.focus_later(fctl)
			_refresh()
			return
		if _fight_person != "" and _person_after_fight and not _person_open():
			_open_person(_fight_person, _end_turn)   # the person's sheet comes back when the fight screen closes
		_fight_person = ""
		_refresh())
	# The game menu (design/ux/game-menu.md): a modal over a dim, above the fight screen (settings only there), below
	# the tooltips
	_menu_dim.name = "MenuDim"
	_menu_dim.color = Color(0, 0, 0, 0.45)
	_menu_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_dim.visible = false
	add_child(_menu_dim)
	var menu_box := CenterContainer.new()
	menu_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(menu_box)
	menu_box.add_child(_menu)
	_menu.visibility_changed.connect(_on_menu_visibility)
	_menu.save_requested.connect(_on_save_requested)
	_menu.load_requested.connect(_on_load_requested)
	_menu.delete_requested.connect(_on_delete_requested)
	_menu.new_game_requested.connect(_on_new_game_requested)
	_menu.quit_requested.connect(_on_quit_requested)
	_menu.wiki_requested.connect(_on_menu_wiki)
	_menu.alert_kind_mute_changed.connect(_on_alert_kind_mute_changed)
	_menu.hints_reset_requested.connect(_on_hints_reset_requested)
	_fight.settings_requested.connect(func(): _open_menu("settings", null, true))
	_fight.formation_diagram_toggled.connect(func(shown: bool):
		if _settings != null and bool(_settings.value("fight_formation_diagram")) != shown:
			_settings.set_value("fight_formation_diagram", shown))
	_fight.modal_open_check = func() -> bool: return (_menu != null and _menu.visible) or (_tips != null and _tips.is_open())
	# The tooltip layer on a high CanvasLayer above OptionButton popups and all UI (ADR-0005, Layout Zones)
	_tips_canvas = TooltipLayer.host_in_canvas_layer(self, _tips)
	_tips.fallback_focus = func() -> Control: return _end_turn
	_tips.busy = _busy   # no tip reads the session while its job runs (ADR-0005)
	_tips.wiki_requested.connect(_open_wiki)
	_tips.tooltip_opened.connect(_on_tooltip_opened)
	_tips.tooltip_locked.connect(_on_tooltip_locked)


## The greybox look: Godot's defaults with opaque panels, so text always sits on a plate, never on the map
## (design/accessibility-requirements.md, text contrast). The real look comes from the art bible.
func _greybox_theme() -> Theme:
	var t := Theme.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.11, 0.12, 0.15, 1.0)
	plate.border_color = Color(0.32, 0.34, 0.4)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(4)
	plate.set_content_margin_all(8)
	t.set_stylebox(&"panel", &"PanelContainer", plate)
	return t


func _process_dim() -> void:
	var mp_open: bool = _mat_picker != null and _mat_picker.visible
	var pp_open: bool = _perk_picker != null and _perk_picker.visible
	var wg_open: bool = _way_glimpse_modal != null and _way_glimpse_modal.visible
	var z7_open: bool = _z7_modal_holder != null and _z7_modal_holder.visible
	_dim.visible = _centre.visible or _comparison.visible or mp_open or pp_open or wg_open or z7_open or _job_kind in ["choose", "mercy", "commit_perk", "way_pick_glimpse"]


func _has_blocking_event() -> bool:
	if session == null or _busy():
		return false
	return str(session.pending_blocker().get("kind", "none")) in ["perk_pick", "way_glimpse", "event", "mercy"]


func _show_loading(text: String) -> void:
	_loading_label.text = text
	_loading.visible = true


# --- State -> display ------------------------------------------------------------------------------------------------

func _refresh() -> void:
	if session == null or GameQuery.player(session).is_empty():
		return
	var snap: Dictionary = StateSnapshot.take(session)
	var clock: Dictionary = GameQuery.clock(session)
	var season_lbl: String = _loc().fmt.season_name(int(clock.get("season", 0)))
	_season.text = _t("ui.map.year", {"p0": season_lbl, "p1": int(clock.year)})   # element 3's short form; the date on hover
	# the cartouche grows with its text, so a long season name or year is never cut by the wiki button (weak-point
	# review 2026-11-24 #8: "date clipped by the buttons"): icon 28 + gap 6 + text + the art's 22 px rims, plus air
	_cartouche.custom_minimum_size.x = maxf(170.0, _season.get_minimum_size().x + 28.0 + 6.0 + 44.0 + 16.0)
	_refresh_boxes(snap)
	_refresh_guidance_hud(snap)
	var s_tex: Texture2D = _season_tex.get(int(GameQuery.clock(session).season))
	_season_icon.texture = s_tex
	_season_icon.visible = s_tex != null
	turn.set_focus_yield(int(GameQuery.season_focus_yield(session).get("pct", 100)))
	_refresh_focus()
	_refresh_outliner()
	_refresh_map(str(snap.location_id))
	_refresh_turn_button()


## Unified lifespan severity for HUD Z1 Lifespan Box (guidance-layer.md Rule 3, F4, AC-GL-11):
## consumes the exact same `session_advisor.json` thresholds as `Advisor.lifespan_severity()`.
static func lifespan_severity_for(age: float, lifespan_cap: float, advisor_cfg: Dictionary) -> String:
	return Advisor.lifespan_severity(age, lifespan_cap, advisor_cfg)


## Computes a Z1 resource-box seasonal delta, guarding unrated `-1 -> >= 0` power transitions
## so the Rating box shows an empty delta (`0.0`) rather than `+(R + 1)` (GL-B08a, AC-GL-10).
static func box_delta_for(key: String, before_val: float, after_val: float) -> float:
	if key == "power" and (before_val < 0.0 or after_val < 0.0):
		return 0.0
	return after_val - before_val


## The resource boxes (hud.md elements 2, 8, 10, 33-35): numbers, the change the last season resolution made (the
## values right after it minus the last seen before it, frozen within the season; none on a new game, a load or a new
## life) and the compact forms.
func _refresh_boxes(snap: Dictionary) -> void:
	var res: Dictionary = GameQuery.resources(session)
	var req: float = GameQuery.level_requirement(session)
	var vals := {"stones": float(snap.linh_thach), "lifespan": float(snap.lifespan), "power": float(res.power),
		"contribution": float(res.contribution)}
	var idx: int = int(GameQuery.clock(session).index)
	var pid: String = str(GameQuery.player(session).id)
	if pid != _seen_player:
		_seen_player = pid
		_seen_index = idx
		_seen_values = {}
		_baseline = {}
	elif idx > _seen_index:
		# the change the resolution made: right after minus right before End turn, frozen until the next End turn
		_baseline = {}
		for k in vals:
			if _seen_values.has(k):
				_baseline[k] = box_delta_for(str(k), float(_seen_values[k]), float(vals[k]))
		_seen_index = idx
	_seen_values = vals
	var delta := func(key: String) -> float: return float(_baseline.get(key, 0.0))
	var compact: bool = _is_compact()
	_z1_boxes.add_theme_constant_override("separation", 3 if compact else 6)
	var w: float = float(_cfg.get("resource_box_width_compact" if compact else "resource_box_width", 112.0 if compact else 144.0))
	for box: ResourceBox in [_stones, _box_life, _box_power, _box_renown, _box_sect]:
		box.set_compact(compact)
		box.set_width(w)
	var cult_w: float = float(_cfg.get("cultivation_box_width_compact", 304.0)) if compact else (float(_cfg.get("cultivation_box_factor", 2.25)) * w)
	_box_cult.set_compact(compact)
	_box_cult.set_width(cult_w)
	var icon_only: bool = get_viewport_rect().size.x < float(_cfg.get("boxes_icon_below", 0))   # drop step 5
	for box: ResourceBox in [_box_power, _box_renown]:
		box.set_icon_only(icon_only)
		if icon_only:
			box.set_width(float(_cfg.get("resource_box_icon_width", 48.0)))
	var shown := func(d: float, decimals: int = 0, suffix: String = "") -> String:
		return HudReadouts.change_mark(d, decimals) if compact else HudReadouts.change_text(d, decimals, suffix)
	var said := func(d: float, decimals: int = 0) -> String:
		var t: String = HudReadouts.change_text(d, decimals)
		return "" if t == "" else (", " + _t("ui.map.up_s_this_season" if d > 0.0 else "ui.map.down_s_this_season", {"p0": t.substr(3)}))
	var short := func(n: float) -> String: return HudReadouts.short_number(n)
	var d: float = delta.call("stones")
	var sfmt: String = _stone_format()
	var stones_disp: String = HudReadouts.decompose_lt(float(snap.linh_thach), sfmt, false, true)
	_stones.show_value(stones_disp, shown.call(d), _t("ui.hud.box.stones") + " " + HudReadouts.format_stones_tooltip(float(snap.linh_thach)) + said.call(d))
	d = delta.call("lifespan")
	var adv_cfg: Dictionary = gd.file("session_advisor") if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor")) else {}
	var life_sev: String = lifespan_severity_for(float(snap.age), float(snap.lifespan), adv_cfg)
	var warn: bool = life_sev != "none"
	var left: String = HudReadouts.years_left_text(float(snap.age), float(snap.lifespan))
	var warn_mark: String = " (!!)" if life_sev == "urgent" else (" (!)" if life_sev == "warn" else "")
	_box_life.show_value(left + warn_mark, shown.call(d, 0, " y"), _t("ui.hud.box.lifespan") + " " + left + said.call(d) + ((", " + _t("ui.map.little_lifespan_left")) if warn else ""))
	var life_col_key: String = "cinnabar_light" if life_sev == "urgent" else "amber_wood"
	var life_col_fallback: Color = Color(0.91, 0.54, 0.47) if life_sev == "urgent" else Color(0.88, 0.63, 0.25)
	_box_life.set_warning(warn, Color.from_string(str(_cfg.get("theme", {}).get("palette", {}).get(life_col_key, "")), life_col_fallback))
	var pct: String = HudReadouts.cultivation_text(float(snap.tu_vi), req)
	var rate: float = 0.0 if bool(res.held) else float(res.rate_pct)   # held: no change (its tooltip says why)
	var rate_str: String = HudReadouts.change_text(rate, 1, "%")
	_box_cult.show_value(str(snap.realm_label) + "  " + pct, rate_str,
		_t("ui.hud.box.cultivation") + " %s, %s" % [str(snap.realm_label), pct] + ((", " + _t("ui.map.up_a_season_here", {"p0": rate_str.substr(3)})) if rate_str != "" else ""))
	_box_cult.bar.value = HudReadouts.cultivation_share(float(snap.tu_vi), req) * 100.0
	if int(res.power) < 0:
		_box_power.show_value("—", "", _t("ui.map.rating_not_rated_yet"))
		if compact and not icon_only:
			_box_power.set_width(82.0)
	else:
		d = delta.call("power")
		var pn: String = ("~" if bool(res.provisional) else "") + short.call(float(res.power))
		_box_power.show_value(pn, shown.call(d), _t("ui.hud.box.power") + " " + pn + said.call(d))
	_box_renown.show_value("—", "", _t("ui.map.renown_not_tracked_yet"))
	if compact and not icon_only:
		_box_renown.set_width(82.0)
	_box_sect.visible = bool(res.in_sect)
	if _sect_divider != null:
		_sect_divider.visible = bool(res.in_sect)
	if bool(res.in_sect):
		d = delta.call("contribution")
		_box_sect.show_value(short.call(float(res.contribution)), shown.call(d), _t("ui.hud.box.sect") + " " + HudReadouts.stones_text(float(res.contribution)) + said.call(d))


## Z1's art and sizes from ui_hud.json "topbar" (art bible 7.13): the strip, sockets, dividers, cartouche, the six
## resource icons and the four season icons; every file that does not load is printed (the glyph stand-in stays), so a
## missing asset is reported, never silent.
func _apply_topbar(strong: Font) -> void:
	var tb: Dictionary = _cfg.get("topbar", {})
	_bar_h = float(_cfg.get("top_bar_height", 56))
	_z1.offset_bottom = BAR_TOP + _bar_h
	for p in [_panel, _places]:   # Z6 starts just below Z1 (Z1a is centred clear of it)
		p.offset_top = BAR_TOP + _bar_h + 8
	var tex := func(key: String) -> Texture2D:
		var path: String = str(tb.get(key, ""))
		if path == "" or not ResourceLoader.exists(path):
			push_warning("top bar: missing %s (%s)" % [key, path])
			return null
		return load(path)
	_strip.texture = tex.call("strip")
	_cartouche.texture = tex.call("cartouche")
	_cartouche.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cartouche.stretch_mode = TextureRect.STRETCH_SCALE
	var divider: Texture2D = tex.call("divider")
	for dv: TextureRect in _dividers:
		dv.texture = divider
	var socket: Texture2D = tex.call("socket")
	var icon_px: float = float(_cfg.get("top_bar_icon", 32))
	var icons: Dictionary = tb.get("icons", {})
	var small_px: int = int(_cfg.get("theme", {}).get("sizes", {}).get("small", 14))
	for pair in [[_stones, "linh_thach"], [_box_life, "lifespan"], [_box_cult, "cultivation"], [_box_power, "rating"],
			[_box_renown, "renown"], [_box_sect, "sect"]]:
		var path: String = str(icons.get(pair[1], ""))
		var t: Texture2D = load(path) if path != "" and ResourceLoader.exists(path) else null
		if t == null:
			push_warning("top bar: missing icon %s (%s)" % [pair[1], path])
		(pair[0] as ResourceBox).set_art(t, socket, icon_px)
		(pair[0] as ResourceBox).set_faces(strong, small_px)
	var seasons: Array = tb.get("seasons", [])
	for k in seasons.size():
		if ResourceLoader.exists(str(seasons[k])):
			_season_tex[k] = load(str(seasons[k]))
		else:
			push_warning("top bar: missing season icon %d (%s)" % [k, seasons[k]])


## The compact layout (hud.md Visual Budget: below compact_below, 1600 x 900 layout px).
func _is_compact() -> bool:
	var v: Vector2 = get_viewport_rect().size
	var below: Array = _cfg.get("compact_below", [1600, 900])
	return v.x < float(below[0]) or v.y < float(below[1])


func _refresh_focus() -> void:
	_focus.text = _t("ui.map.focus") + " " + turn.focus_label() + "  ▾"
	_zoom_button.text = _t("ui.map.continent_view") if _map.is_region_zoom() else _t("ui.map.region_view")
	_layout_bottom_toolbar.call_deferred()


func _refresh_turn_button() -> void:
	if _is_ended_playthrough():
		_end_turn.text = _t("ui.map.life_ended")
		_end_turn.disabled = true
		_focus.disabled = true
		TooltipLayer.set_tip(_end_turn, _t("ui.map.this_life_has_ended_open_game_menu_for_new_g"))
		_turn_note.text = _t("ui.map.this_life_has_ended_viewing_chronicle_and_wo")
		_turn_note.visible = true
		return
	_end_turn.disabled = false
	_focus.disabled = false
	if session != null and not _busy() and session.has_pending_mercy() and not session.has_pending_event():
		_end_turn.text = _t("ui.map.mercy_waiting")
		TooltipLayer.set_tip(_end_turn, _t("ui.map.decide_whether_to_spare_or_kill_your_defeate"))
		_turn_note.text = turn.fallback_note
		return
	_end_turn.text = turn.button_label()
	var g: Dictionary = turn.gate()
	TooltipLayer.set_tip(_end_turn, g.reason if not g.ok else _t("ui.map.end_the_season_enter"))
	_turn_note.text = turn.fallback_note
	_turn_note.visible = _turn_note.text != ""
	var rem_n: int = turn.reminder_count()
	_reminder_pip.visible = rem_n > 0 and not _is_ended_playthrough()
	if _reminder_pip.visible:
		_reminder_pip_lbl.text = _t("ui.map.label", {"p0": rem_n})
		TooltipLayer.set_tip(_reminder_pip, turn.reminder_tooltip())
	_refresh_sealing_strip()
	_refresh_multi_strip()


func _refresh_sealing_strip() -> void:
	if session == null or _busy():
		_sealing_strip.visible = false
		return
	var sj_v: Variant = GameQuery.sealing_job(session)
	if not (sj_v is Dictionary):
		_sealing_strip.visible = false
		_sealing_cancel_armed = false
		return
	var sj: Dictionary = sj_v as Dictionary
	var cur_s: int = int(sj.get("current_season_num", 1))
	var tot_s: int = maxi(1, int(sj.get("total_seasons", 2)))
	var done_s: int = int(sj.get("elapsed_seasons", 0))
	_sealing_strip.visible = true
	_sealing_label.text = "Sealing Talisman Treasure: season %d of %d (%s)" % [
		cur_s,
		tot_s,
		str(sj.get("sealed_art_name", sj.get("sealed_art_id", ""))),
	]
	_sealing_bar.min_value = 0.0
	_sealing_bar.max_value = float(tot_s)
	_sealing_bar.value = float(done_s)
	var stop_latched: bool = bool(sj.get("stop_latched", false))
	_sealing_stop_btn.text = _t("ui.map.stop_latched") if stop_latched else _t("ui.map.stop_esc")
	_sealing_stop_btn.disabled = stop_latched
	var paused: bool = bool(sj.get("paused", false))
	_sealing_step_btn.text = _t("ui.map.continue_sealing") if paused else _t("ui.map.advance_season")
	_sealing_step_btn.disabled = not bool(sj.get("can_continue", false))
	_sealing_cancel_btn.text = _t("ui.map.confirm_cancel") if _sealing_cancel_armed else _t("ui.map.cancel_sealing")
	_sealing_cancel_btn.disabled = not bool(sj.get("can_cancel", false))


func _refresh_map(location_id: String) -> void:
	if _region_font != null:   # names and great sects' holdings are common knowledge; rebaked only on a holder change
		_map.set_regions(GameQuery.regions(session), _region_font)
		_regions_set = true
	var places: Array = []
	_known_cache = GameQuery.known_places(session)
	for p in _known_cache:
		places.append({"id": str(p.id), "name": str(p.name), "tile": Vector2i(int(p.tile[0]), int(p.tile[1])), "kind": str(p.get("kind", "")), "rec": p})
	var here: Dictionary = GameQuery.here(session)
	var tile := Vector2i(-1, -1)
	if here.has("tile"):
		tile = Vector2i(int(here.tile[0]), int(here.tile[1]))
	_map.set_state(places, tile, location_id, turn.destination_id)
	_gp_map_overlay_cache = GameQuery.map_great_projects(session)
	_map.set_great_projects(_gp_map_overlay_cache)
	if _gp_prev_by_place.is_empty():
		_snapshot_gp_overlay_state(_gp_map_overlay_cache)
	_map.set_season(_season_shot if _season_shot >= 0 else int(GameQuery.clock(session).season))   # the alive layer's snow line
	_map.set_bubbles(_bubbles(places, location_id, tile))
	_sync_map_blocked_rects()


## Pushes current visible HUD and Z6 panel screen rectangles to MapView so map bubbles and place nameplates clear them.
func _sync_map_blocked_rects() -> void:
	if not is_inside_tree() or _map == null:
		return
	var rects: Array = []
	for z in _zones:
		if (z as Control).visible:
			rects.append((z as Control).get_global_rect())
	if _alert_row.visible:
		rects.append(_alert_row.get_global_rect())
	var note_ctl: Control = get_node_or_null("GreyboxNote") as Control
	if note_ctl != null and note_ctl.visible:
		rects.append(note_ctl.get_global_rect())
	if _mode_legend.visible:
		rects.append(_mode_legend.get_global_rect())
	if _win.visible:
		rects.append(_win.get_global_rect())
	if _panel.visible:
		rects.append(_panel.get_global_rect())
	if _places.visible:
		rects.append(_places.get_global_rect())
	_map.set_blocked_rects(rects)


## The --relationships-fixture view: the first people of the world (real records, so real portraits) with one sample
## tie each of the main kinds, and three met with no tie. Display only; nothing in the world changes.
func _relationships_fixture() -> Dictionary:
	var kinds: Array = [["pinned", {"kind": "master", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
		["pinned", {"kind": "ket_nghia", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
		["feud", {"kind": "feud", "strength": -1, "band": "", "direction": "toward_you", "inherited": true, "cause": "your master killed his brother"}],
		["soft", {"kind": "friend", "strength": 52, "band": "firm", "direction": "", "inherited": false, "cause": "shared a road"}],
		["soft", {"kind": "enmity", "strength": 20, "band": "faint", "direction": "toward_them", "inherited": false, "cause": "a slight at the market"}],
		["soft", {"kind": "debt", "strength": 70, "band": "deep", "direction": "you_owe", "inherited": false, "cause": "saved your life"}]]
	var ties: Array = []
	var met: Array = []
	var ids: Array = []
	# --crowded: a full page (the evidence for crowding, weak-point review 2026-11-24: "retake evidence with a populated
	# test world"): 24 ties and 12 people met
	var n_ties: int = 24 if _args.has("--crowded") else kinds.size()
	var n_met: int = 12 if _args.has("--crowded") else 3
	for pl in [{"id": _here_id()}] + GameQuery.known_places(session):   # here first, then the known places
		for rec in GameQuery.people_at(session, str(pl.id)):
			if not ids.has(str(rec.id)):
				ids.append(str(rec.id))
		if ids.size() >= n_ties + n_met:
			break
	var atts: Array = [62, 80, -70, 41, -25, 15, 5, 0, -8, 33, -45, 90, 12, -12]
	for pid in ids.slice(0, n_ties + n_met):
		var pv: Dictionary = GameQuery.person(session, str(pid))
		var att: int = atts[(ties.size() + met.size()) % atts.size()]
		var row := {"partner_id": str(pid), "partner": str(pv.name), "alive": true, "realm": str(pv.realm_label), "place": str(pv.place),
			"attitude": att, "band_word": GameQuery.attitude_band(gd, att), "sect": str(pv.sect), "portrait": pv.portrait}
		if ties.size() < n_ties:
			var k: Array = kinds[ties.size() % kinds.size()]
			row["kinds"] = [k[1]]
			row["group"] = k[0]
			row["favour"] = ""
			row["strength"] = maxi(0, int(k[1].strength))
			ties.append(row)
		else:
			met.append({"id": str(pid), "name": row.partner, "realm": row.realm, "place": row.place, "attitude": att,
				"band_word": row.band_word, "alive": true, "sect": row.sect, "portrait": row.portrait})
	var soft: int = ties.filter(func(t): return str(t.group) == "soft").size()
	return {"cap": 16, "held": ties.size(), "outside_cap": maxi(0, ties.size() - 16), "soft_used": soft, "soft_limit": 14, "room": maxi(0, 14 - soft),
		"next_evict": {}, "ties": ties, "met": met}


## The --sect-member-fixture view: a real Great Sect (real seat art, portraits, and formations taught) overlaid with a
## deterministic member rank ladder, promotion checklist, and standing meters. Display only; nothing in the world changes.
func _sect_member_fixture() -> Dictionary:
	var loose_v: Dictionary = GameQuery.sect(session, "")
	var greats: Array = Array(loose_v.get("great", []))
	var chosen: Dictionary = {}
	var chosen_id: String = ""
	for g in greats:
		var sid: String = str(g.get("id", ""))
		if sid == "":
			continue
		var cand: Dictionary = GameQuery.sect(session, sid)
		if not Array(cand.get("teaching", [])).is_empty():
			chosen = cand.duplicate(true)
			chosen_id = sid
			break
	if chosen.is_empty() and not greats.is_empty():
		chosen_id = str(greats[0].get("id", ""))
		chosen = GameQuery.sect(session, chosen_id).duplicate(true)
	if chosen.is_empty():
		return loose_v
	var mcfg: Dictionary = gd.file("sects_members")
	var rnames: Dictionary = mcfg.get("rank_names", {})
	var raw_ladder: Array = Array(gd.world_gen().get("sects", {}).get("rank_ladder", ["outer", "inner", "core", "elder", "head"]))
	var cur_rank: String = str(raw_ladder[1]) if raw_ladder.size() > 1 else str(raw_ladder[0])
	var nxt_rank: String = str(raw_ladder[2]) if raw_ladder.size() > 2 else ""
	var ladder: Array = []
	for r in raw_ladder:
		var rk: String = str(r)
		ladder.append({"rank": rk, "name": str(rnames.get(rk, rk)), "current": rk == cur_rank})
	var pgate: Dictionary = Dictionary(mcfg.get("promotion", {})).get(nxt_rank, {})
	var need_realm_idx: int = int(pgate.get("realm", 1))
	var need_realm: String = str(gd.realm(need_realm_idx).get("name", "Trúc Cơ"))
	var need_contrib: int = int(pgate.get("contribution", 600))
	var need_standing: int = int(float(pgate.get("standing", 25)))
	var cur_contrib: int = maxi(120, int(need_contrib * 0.7))
	var cur_standing: int = maxi(30, need_standing + 12)
	var hostile_th: float = float(mcfg.get("hostile_threshold", -30))
	chosen["mode"] = "member"
	chosen["in_sect"] = true
	chosen["join"] = {}
	chosen["great"] = []
	chosen["you"] = {
		"rank": cur_rank,
		"rank_name": str(rnames.get(cur_rank, cur_rank)),
		"contribution": cur_contrib,
		"standing": cur_standing,
		"hostile": false,
	}
	chosen["ladder"] = ladder
	chosen["next"] = {
		"rank": nxt_rank,
		"rank_name": str(rnames.get(nxt_rank, nxt_rank)) if nxt_rank != "" else "",
		"top": nxt_rank == "",
		"reachable": nxt_rank != "",
		"cost": need_contrib,
		"missing": [_t("ui.map.needs_contribution_have", {"p0": need_contrib, "p1": cur_contrib})],
		"gate": [
			{"label": "realm", "have": need_realm, "need": need_realm, "met": true},
			{"label": "contribution", "have": cur_contrib, "need": need_contrib, "met": false},
			{"label": "standing", "have": cur_standing, "need": need_standing, "met": true},
		],
	}
	chosen["leave_preview"] = {
		"standing_now": float(cur_standing),
		"desert_standing": hostile_th,
		"desert_hostile": true,
		"hostile_threshold": hostile_th,
	}
	var others: Array = []
	var other_vals: Array = [28.0, -36.0]
	for g in greats:
		if str(g.get("id", "")) == chosen_id:
			continue
		var st_v: float = float(other_vals[others.size()])
		others.append({
			"id": str(g.get("id", "")),
			"name": str(g.get("name", "")),
			"standing": st_v,
			"hostile": st_v <= hostile_th,
		})
		if others.size() >= other_vals.size():
			break
	chosen["others"] = others
	var teach: Array = Array(chosen.get("teaching", []))
	for i in teach.size():
		var item: Dictionary = Dictionary(teach[i])
		if i == 0:
			item["known"] = true
			item["ok"] = false
			item["reason"] = ""
		elif i == 1:
			item["known"] = false
			item["ok"] = true
			item["reason"] = ""
		else:
			item["known"] = false
			item["ok"] = false
			item["reason"] = _t("ui.map.requires_rank", {"p0": str(item.get("rank_name", ""))})
		teach[i] = item
	chosen["teaching"] = teach
	return chosen


## HUD Z3: the player's painted portrait (PortraitPicker; the grey face stays while none is installed).
func _set_hud_portrait(f: Dictionary) -> void:
	var t: Texture2D = PortraitPicker.texture_for(f)
	if t == null:   # no portrait: the obvious placeholder (.claude/rules/ui-code.md, user 2026-11-24)
		t = PlaceholderArt.texture()
		TooltipLayer.set_tip(_portrait, _t("ui.map.placeholder") + " · " + _t("ui.map.no_portrait_yet"))
	if t == _hud_portrait_src and _portrait.icon != null:
		return
	_hud_portrait_src = t
	_portrait.icon = Illustrated.top_crop_square(t) if t.get_height() > t.get_width() else t
	_portrait.expand_icon = true
	_portrait.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait.add_theme_constant_override("icon_max_width", 76)


## The bubbles for the map (design/ux/hud.md, Map bubbles): yours, the abode's, and the area bubbles from BubbleModel
## over what the player knows.
func _bubbles(places: Array, here_id: String, here_tile: Vector2i) -> Array:
	var out: Array = []
	var c: Dictionary = GameQuery.player(session)
	var ptex: Texture2D = PortraitPicker.texture_for(c.get("portrait", {}))
	_set_hud_portrait(c.get("portrait", {}))
	if here_tile.x >= 0:
		out.append({"kind": "player", "place_id": here_id, "tile": here_tile, "player_tex": ptex,
			"tooltip": "%s — %s — %s (%s)" % [c.name, c.realm_label, str(GameQuery.here(session).get("name", "")), _t("ui.map.click_character_sheet")]})
	var home: Dictionary = GameQuery.place(session, str(c.home_id)) if str(c.home_id) != "" else {}
	if not home.is_empty() and home.has("tile"):
		out.append({"kind": "abode", "place_id": str(c.home_id), "tile": Vector2i(int(home.tile[0]), int(home.tile[1])),
			"tooltip": _t("ui.map.your_abode_at") + " " + str(home.name) + " (" + _t("ui.map.click_open_it") + ")"})
	var known: Dictionary = {}
	var by_id: Dictionary = {}
	for pl in places:
		known[pl.id] = true
		by_id[pl.id] = pl
	var cfg: Dictionary = _bubble_cfg()
	var links: Dictionary = {here_id: _trip_links(here_id, here_tile, places, float(cfg.get("trip_seasons", 1.0)))}
	var dist: Dictionary = BubbleModel.distances(here_id, links, known, float(cfg.get("trip_seasons", 1.0)))
	var met_here: int = GameQuery.people_at(session, here_id).size()   # everyone here, met or not (design/ux/person.md)
	var kinds_by_place: Dictionary = {}
	for id in dist:
		var rec: Dictionary = by_id.get(id, {}).get("rec", {})
		var can_work: bool = Advisor.can_work_here(session) if id == here_id else bool(rec.get("bounties", false))
		var k: Dictionary = BubbleModel.kinds_for(rec, id == here_id, met_here, can_work, Array(cfg.get("explore_kinds", [])))
		if not k.is_empty():
			kinds_by_place[id] = k
	var locked: bool = session.has_pending_event() or session.has_pending_mercy()
	for b in BubbleModel.build(kinds_by_place, dist, here_id, int(cfg.get("max", 12))):
		var pl: Dictionary = by_id.get(b.place_id, {})
		if pl.is_empty():
			continue
		var name: String = str(pl.name)
		var away: String = _t("ui.map.here") if b.place_id == here_id else (_t("ui.map.season_s_away", {"p0": ("%.1f" % (float(b.seasons)))}))
		var tip: String = "%s — %s, %s" % [_kind_name(b.kind, int(b.count)), name, away]
		var lock: bool = locked and b.place_id == here_id and BubbleModel.is_free_here(b.kind) and b.kind == "market"
		if lock:
			tip += " — " + _t("ui.map.locked_while_an_event_waits_look_only")
		out.append({"kind": b.kind, "place_id": b.place_id, "count": b.count, "tile": pl.tile, "tooltip": tip, "locked": lock})
	return out


## Route seasons from the player's place to each known place near enough to matter, by the same terrain route the
## game's Travel uses (TravelGrid.trip; the road network when there is no grid route), as direct links for
## BubbleModel. Cached until the player moves or the season changes.
func _trip_links(here_id: String, here_tile: Vector2i, places: Array, reach: float) -> Array:
	var key: String = "%s|%d" % [here_id, session.season_index()]
	if key == _trip_key:
		return _trip_cache
	var out: Array = []
	var radius: float = float(_bubble_cfg().get("prefilter_tiles_per_season", 90.0)) * reach
	for pl in places:
		if pl.id == here_id or here_tile.x < 0 or Vector2(pl.tile - here_tile).length() > radius:
			continue
		var t: float = GameQuery.route_seasons(session, str(pl.id))
		if t >= 0.0 and t <= reach + 1e-9:
			out.append({"to": str(pl.id), "seasons": t})
	_trip_key = key
	_trip_cache = out
	return out


## Opens or closes the Places panel (P, or its Z2 button).
func _toggle_places(opener: Control) -> void:
	if _busy():
		return
	if _places.visible:
		_places.close_panel()
		return
	_panel.close_panel()
	_win.close_panel()
	var here_id: String = _here_id()
	var here: Dictionary = GameQuery.here(session)
	var cfg: Dictionary = _bubble_cfg()
	var met_here: int = GameQuery.people_at(session, here_id).size()   # everyone here, met or not (design/ux/person.md)
	var rows: Array = []
	var here_actions: Array = []
	var gp_by_pid: Dictionary = {}
	for raw_gp in GameQuery.map_great_projects(session):
		if raw_gp is Dictionary:
			var gpid: String = str((raw_gp as Dictionary).get("place_id", ""))
			if gpid != "":
				gp_by_pid[gpid] = (raw_gp as Dictionary).duplicate(true)
	for p in GameQuery.known_places(session):
		var is_here: bool = str(p.id) == here_id
		var can_work: bool = Advisor.can_work_here(session) if is_here else bool(p.get("bounties", false))
		var kinds: Dictionary = BubbleModel.kinds_for(p, is_here, met_here, can_work, Array(cfg.get("explore_kinds", [])))
		var acts: Array = []
		for k in BubbleModel.KINDS:
			if kinds.has(k):
				acts.append(k)
		if is_here:
			here_actions = acts.filter(func(k): return BubbleModel.is_free_here(k))
			if not here_actions.has("refining"):
				here_actions.append("refining")
		var fee: Dictionary = session.teleport_fee(str(p.id))
		var row_d: Dictionary = {"id": str(p.id), "name": str(p.name), "region": str(p.region_name),
			"kind": str(p.get("kind", "")), "danger": int(p.get("danger", 0)),
			"match": float(p.land_match), "holder": str(p.holder_name),
			"people": met_here if is_here else -1, "actions": acts, "here": is_here, "seasons": 0.0 if is_here else -1.0,
			"seasons_known": is_here, "fee": int(fee.get("fee", -1)) if not fee.is_empty() else -1}
		if gp_by_pid.has(str(p.id)):
			row_d["great_project"] = gp_by_pid[str(p.id)]
		rows.append(row_d)
	var clues: Array = session.clue_lines() if GameQuery.has_clues(session) else []
	_sync_compact_windows(false)
	_places.open_panel(str(here.get("name", "")), here_actions, session.has_pending_event() or session.has_pending_mercy(), rows, clues, opener)
	_refresh()


## Works out a few of the Places panel's route times each frame (the game's own terrain route, as Travel uses), so the
## panel never stalls the screen.
func _fill_place_routes() -> void:
	if not _places.visible or _busy():
		return
	var pending: Array = _places.pending_ids()
	if pending.is_empty():
		return
	for id in pending.slice(0, int(_greybox().get("routes_per_frame", 3))):
		_places.set_seasons(id, GameQuery.route_seasons(session, id))


## A season or an event can move the player, reveal places and change what can be done here, so an open Places panel
## is rebuilt from the new state (its route times are worked out again from the new place).
func _rebuild_places() -> void:
	if not _places.visible:
		return
	_places.close_panel()
	_toggle_places(_places_button)


func _on_places_selected(place_id: String) -> void:
	var rec: Dictionary = GameQuery.place(session, place_id)
	if rec.has("tile"):
		_map.centre_on(Vector2i(int(rec.tile[0]), int(rec.tile[1])))


func _open_place_details(place_id: String) -> void:
	if _busy():
		return
	var rec: Dictionary = GameQuery.place(session, place_id)
	var lines: Array = [str(rec.get("name", "")) + " — " + str(rec.get("kind", "")).replace("_", " "), ""]
	var lore: Dictionary = GameQuery.place_lore(session, place_id)
	for key in ["look", "lore", "history"]:   # the place's own description first (the place catalogue)
		if str(lore.get(key, "")) != "":
			lines.append(str(lore[key]))
			lines.append("")
	lines.append_array(GameQuery.place_lines(session, place_id))
	_places.close_panel()
	_sync_compact_windows(false)
	_panel.open_panel(_t("ui.map.place"), lines, _places_button, _map.place_art(int(rec.get("continent_id", -1))))


## Opens the province panel on province [param province_id] (a click on open land; design/ux/province-panel.md).
func _open_province(province_id: int) -> void:
	if _busy() or province_id <= 0:
		return
	_places.close_panel()
	_panel.close_panel()
	_open_window("provinces", str(province_id), "", _map)


## The province map modes (design/ux/province-panel.md, open question 4): "development" tints each province from pale
## to deep red by its development; "goods" by its main good (herbs green, ore slate, beast parts brown, specialties
## violet; wilderness paler); "" turns them off.
func _set_province_mode(mode: String) -> void:
	if session == null:
		return
	var colours: Dictionary = {}
	var goods_map: Dictionary = {}
	var provs: Array = GameQuery.provinces(session)
	if mode == "development":
		var top: float = 1.0
		for r in provs:
			top = maxf(top, float(r.get("stats", {}).get("development", 0)))
		for r in provs:
			var d: float = float(r.get("stats", {}).get("development", 0)) / top
			var c := Color(0.96, 0.9, 0.72).lerp(Color(0.62, 0.12, 0.08), sqrt(clampf(d, 0.0, 1.0)))
			colours[int(r.id)] = Color(c, 0.85 if str(r.get("kind", "")) == "settlement" else 0.35)
	elif mode == "goods":
		var hue: Dictionary = MapView.goods_palette(_map.is_colourblind())
		var reg_names: Dictionary = {}
		for rg in GameQuery.regions(session):
			if rg is Dictionary:
				reg_names[int((rg as Dictionary).get("grid_id", 0))] = str((rg as Dictionary).get("name", ""))
		for r in provs:
			var st: Dictionary = Dictionary(r.get("stats", {}))
			var pid_i: int = int(r.id)
			var g: String = str(st.get("main_good", ""))
			for k in hue:
				if g.begins_with(k):
					var c: Color = hue[k]
					colours[pid_i] = Color(c, 0.85 if str(r.get("kind", "")) == "settlement" else 0.45)
			var g_icon: String = str(st.get("main_good_icon", ""))
			var g_item: String = str(st.get("main_good_item", ""))
			var g_name: String = str(st.get("main_good_item_name", ""))
			var r_name: String = str(r.get("region_name", ""))
			if r_name == "":
				r_name = str(reg_names.get(int(r.get("region", 0)), ""))
			var cls_lbl: String = ProvinceWindow.good_name(g) if g != "" else ""
			if g_icon != "" or g_item != "" or g != "":
				goods_map[pid_i] = {
					"icon": g_icon,
					"good_id": g_item,
					"class_id": g,
					"name": g_name if g_name != "" else g,
					"kind": str(r.get("kind", "")),
					"is_specialty": bool(st.get("main_good_is_specialty", false)),
					"output_lt": float(st.get("main_good_output", 0.0)),
					"region_name": r_name,
					"class_label": cls_lbl,
				}
	_active_map_mode = mode
	for k in _mode_buttons:
		(_mode_buttons[k] as Button).set_pressed_no_signal(k == mode)
	_map.set_province_colours(colours, mode)
	_map.set_province_goods(goods_map if mode == "goods" else {})
	_update_mode_legend(mode)
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()


## Updates the compact Rosewood & Brass legend micro-pill above Z4 for "development" and "goods" modes; hides in terrain mode.
func _update_mode_legend(mode: String) -> void:
	for c in _mode_legend.get_children():
		_mode_legend.remove_child(c)
		c.queue_free()
	if mode != "development" and mode != "goods":
		_mode_legend.visible = false
		return
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_mode_legend.add_child(row)
	var title := Label.new()
	title.text = _t("ui.map.dev") if mode == "development" else _t("ui.map.goods")
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#E8C87A"))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	if mode == "development":
		var low_lbl := Label.new()
		low_lbl.text = _t("ui.map.low")
		low_lbl.add_theme_font_size_override("font_size", 11)
		low_lbl.add_theme_color_override("font_color", Color("#E8D9B5"))
		low_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(low_lbl)
		var grad := Control.new()
		grad.name = "DevGradientBar"
		grad.custom_minimum_size = Vector2(68, 10)
		grad.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grad.draw.connect(func():
			var steps: int = 16
			var sw: float = grad.size.x / float(steps)
			for i in steps:
				var t: float = float(i) / float(steps - 1)
				var col: Color = Color(0.96, 0.9, 0.72).lerp(Color(0.62, 0.12, 0.08), sqrt(t))
				grad.draw_rect(Rect2(Vector2(float(i) * sw, 0.0), Vector2(ceilf(sw), grad.size.y)), col)
			grad.draw_rect(Rect2(Vector2.ZERO, grad.size), Color("#C9A25A", 0.85), false, 1.0))
		row.add_child(grad)
		var high_lbl := Label.new()
		high_lbl.text = _t("ui.map.high")
		high_lbl.add_theme_font_size_override("font_size", 11)
		high_lbl.add_theme_color_override("font_color", Color("#E8D9B5"))
		high_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(high_lbl)
	else:
		var gpal: Dictionary = MapView.goods_palette(_map.is_colourblind())
		var tint_note: String = _t("ui.map.legend_goods_tint_note")
		var entries: Array = [
			["herb", gpal["herb"], _t("ui.map.herbs"), "res://assets/icons/trade_goods/class_herb1.png", _t("ui.map.legend_goods_herb_summary")],
			["ore", gpal["ore"], _t("ui.map.ore"), "res://assets/icons/trade_goods/class_ore1.png", _t("ui.map.legend_goods_ore_summary")],
			["beast", gpal["beast"], _t("ui.map.beasts"), "res://assets/icons/trade_goods/class_beast1.png", _t("ui.map.legend_goods_beast_summary")],
			["special", gpal["special"], _t("ui.map.specialties"), "res://assets/icons/trade_goods/class_special1.png", _t("ui.map.legend_goods_special_summary")],
		]
		for entry in entries:
			var item := HBoxContainer.new()
			item.name = "LegendChip_" + str(entry[0])
			item.mouse_filter = Control.MOUSE_FILTER_IGNORE
			item.add_theme_constant_override("separation", 4)
			var chip := PanelContainer.new()
			chip.custom_minimum_size = Vector2(10, 10)
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var csb := StyleBoxFlat.new()
			csb.bg_color = entry[1] as Color
			csb.border_color = Color("#C9A25A", 0.78)
			csb.set_border_width_all(1)
			csb.set_corner_radius_all(2)
			chip.add_theme_stylebox_override(&"panel", csb)
			item.add_child(chip)
			var gtex: Texture2D = MapView.good_icon_texture(str(entry[3]))
			if gtex != null:
				var ic := TextureRect.new()
				ic.name = "LegendClassIcon"
				ic.texture = gtex
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				ic.custom_minimum_size = Vector2(16, 16)
				ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				item.add_child(ic)
			var lbl := Label.new()
			lbl.text = str(entry[2])
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.add_theme_color_override("font_color", Color("#E8D9B5"))
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			item.add_child(lbl)
			TooltipLayer.set_tip(item, {
				"id": "legend_goods_" + str(entry[0]),
				"title": str(entry[2]),
				"summary": str(entry[4]),
				"lines": [tint_note],
			})
			row.add_child(item)
	_mode_legend.visible = not _full.visible


## Opens the place panel of the place with continent id [param cid] (from the province panel's Places tab).
func _open_place_by_continent_id(cid: int) -> void:
	for p in _known_cache:   # session ids are strings ("l1"); match the authored continent id only
		if int(p.get("continent_id", -1)) == cid:
			_open_place_details(str(p.id))
			return


func _kind_name(kind: String, count: int) -> String:
	match kind:
		"market": return _t("ui.map.market")
		"sect": return _t("ui.map.sect")
		"work": return _t("ui.map.missions_and_bounties")
		"people": return _t("ui.map.people_here") + " (%d)" % count
		"explore": return _t("ui.map.explore")
	return kind


# --- Actions ---------------------------------------------------------------------------------------------------------

## True while the session is busy on the worker thread: the HUD is inert then and must not read the session
## (BackgroundCall's contract; design/ux/hud.md, The turn: "While a season resolves").
func _busy() -> bool:
	return session == null or _job.is_running() or (turn != null and turn.resolving)


func _on_place_clicked(place_id: String) -> void:
	if _busy():
		return
	if place_id == _here_id():
		_open_comparison(TurnController.FOCUS_CULTIVATE, "")
	else:
		_open_comparison(TurnController.FOCUS_TRAVEL, place_id)


func _toggle_zoom() -> void:
	if session == null:
		return
	if _busy():
		return
	var here: Dictionary = GameQuery.here(session)
	var at := Vector2(-1, -1)
	if here.has("tile"):
		at = Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5)
	_map.set_region_zoom(not _map.is_region_zoom(), at)


func _on_bubble_pressed(kind: String, place_id: String) -> void:
	if _busy():
		return
	var here: String = _here_id()
	match kind:
		"player":
			_open_sheet_from(_portrait)
			return
		"abode":
			if _is_ended_playthrough():
				_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
				return
			_open_full("abode")   # the abode screen (design/ux/abode-screen.md)
			return
		"refining":
			_open_full("refining", "tab:0|return:map")
			return
	if place_id != here:
		if _is_ended_playthrough():
			_open_place_details(place_id)
			return
		_open_comparison(TurnController.FOCUS_TRAVEL, place_id)
		return
	match kind:
		"market":
			_sync_compact_windows(false)
			_open_market(here)
		"sect":
			_open_window("sect", "", "", _end_turn)   # the sect window (design/ux/sect-window.md)
		"people":
			_sync_compact_windows(false)
			_open_people_here(here)
		"work":
			_open_comparison(TurnController.FOCUS_MISSION, "")
		"explore":
			_open_comparison(TurnController.FOCUS_EXPLORE, "")


## Opens the Two-Tier MarketWindow (Z6 side panel, width 0.62) for [param place_id] via WindowHost (m1-mk-009).
func _open_market(place_id: String, section: String = "") -> void:
	_hide_legacy_people_list()
	_panel.close_panel()
	_places.close_panel()
	_open_window("market", place_id, section, _end_turn)


## The market's current stock, read only (kept for legacy callers; TextPanel renders the empty-stock notice itself).
func _market_lines(place_id: String) -> Array:
	var lines: Array = [_t("ui.map.the_trade_window_is_not_in_the_greybox_yet"), ""]
	lines.append_array(GameQuery.market_lines(session, place_id))
	return lines


## Opens the scrollable Rosewood & Brass People Here panel via TextPanel.open_people_here with all cultivators present.
## With one person it opens their window at once, as the HUD's people bubble does (design/ux/person.md).
func _open_people_here(place_id: String) -> void:
	_hide_legacy_people_list()
	var people: Array = GameQuery.people_at(session, place_id)
	if people.size() == 1:
		_open_person(str(people[0].id), _end_turn)
		return
	var place_rec: Dictionary = GameQuery.place(session, place_id)
	var cards: Array = []
	for x in people:
		var pid: String = str(x.get("id", ""))
		var pv: Dictionary = GameQuery.person(session, pid)
		var pspec: Variant = pv.get("portrait", {})
		var tex: Texture2D = PortraitPicker.texture_for(pspec as Dictionary) if (pspec is Dictionary and not (pspec as Dictionary).is_empty()) else null
		var sect_str: String = str(pv.get("sect", ""))
		var rank_str: String = str(pv.get("rank", ""))
		if sect_str != "" and rank_str != "":
			sect_str = "%s · %s" % [sect_str, rank_str]
		var is_met: bool = bool(pv.get("met", x.get("met", false)))
		var is_pinned: bool = _pins != null and _pins.has(_world_key(), pid)
		var band: String = str(pv.get("band", "")).strip_edges()
		var stance_label: String = (band.substr(0, 1).to_upper() + band.substr(1)) if band != "" else ""
		var entry: Dictionary = {
			"id": pid,
			"name": str(pv.get("name", x.get("name", ""))),
			"realm_label": str(pv.get("realm_label", x.get("realm_label", ""))),
			"sect": sect_str,
			"sect_id": str(pv.get("sect_id", "")),
			"met": is_met,
			"pinned": is_pinned,
			"portrait": tex,
		}
		if is_met:
			if stance_label != "":
				entry["stance"] = stance_label
			elif pv.has("attitude"):
				entry["attitude"] = int(pv.get("attitude", 0))
		cards.append(entry)
	_panel.open_people_here({
		"title": _t("ui.map.people_here"),
		"place_name": str(place_rec.get("name", "")),
		"locked": session.has_pending_event(),
		"people": cards,
	}, _end_turn)


func _hide_legacy_people_list() -> void:
	_people_list.visible = false
	for c in _people_list.get_children():
		_people_list.remove_child(c)
		c.queue_free()


## Opens the person window for [param person_id]; the player's own name opens the character sheet instead.
func _open_person(person_id: String, opener: Control) -> void:
	if _busy():
		return
	var v: Dictionary = GameQuery.person(session, person_id)
	if v.is_empty():
		_panel.open_panel(_t("ui.map.person"), [_t("ui.map.no_record_of_this_person")], opener)
		return
	if bool(v.get("is_player", false)):
		_open_sheet_from(opener)
		return
	if bool(v.get("is_beast", false)) and session != null:
		var bv: Dictionary = GameQuery.beasts(session, person_id)
		for raw_b in Array(bv.get("beasts", [])):
			if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == person_id:
				_panel.close_panel()
				_places.close_panel()
				_people_list.visible = false
				_open_window("beasts", person_id, "beasts", opener)
				return
	_panel.close_panel()
	_places.close_panel()
	_people_list.visible = false
	_open_window("character", person_id, "", opener)   # the character sheet about them (one window for everyone)


## True while the window host shows another person's character sheet.
func _person_open() -> bool:
	return _win.visible and _win.current() is CharacterWindow and (_win.current() as CharacterWindow).shows_other()


## The id of the person whose sheet is open ("" when none).
func _person_shown() -> String:
	return str(_win.current().view.get("id", "")) if _person_open() else ""


## Closes the window host when it shows another person (the old person window's close).
func _close_person() -> void:
	if _person_open():
		_win.close_panel()


## Plays a practice fight with [param person_id] on the fight screen (a read: nothing changes).
func _open_practice_fight(person_id: String) -> void:
	if _busy():
		return
	var f: Dictionary = GameQuery.practice_fight(session, person_id)
	if not bool(f.get("ok", false)):
		_win.show_reply([str(f.get("reason", _t("ui.map.the_fight_could_not_run")))])
		return
	_tips.close_all()
	_fight_person = person_id   # the sheet steps aside while the fight plays; it comes back when the fight screen closes
	_win.close_panel()
	_fight.open_fight(f, _t("ui.map.practice_fight_a_preview_nothing_changes"))


## Executes an NPC Interaction & Dialogue (#30) verb through GameSession.interact on the worker thread.
func _on_verb(person_id: String, verb_id: String, params: Dictionary = {}) -> void:
	if _busy() or person_id == "" or verb_id == "":
		return
	if _is_ended_playthrough():
		_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
		return
	_job_kind = "interact"
	_talk_target = person_id
	_job.start(session.run.bind(session.interact.bind(person_id, verb_id, params)))


func _on_interact_done(result: Dictionary) -> void:
	var lines: Array = Array(result.get("lines", []))
	if lines.is_empty() and str(result.get("reply", "")) != "":
		lines = [str(result.get("reply", ""))] + Array(result.get("effect_lines", []))
	_last_action_line = ("ok: " if bool(result.get("ok", false)) else "refused: ") + (str(lines[0]) if not lines.is_empty() else "")
	if not _person_open() or _person_shown() != _talk_target:
		_open_person(_talk_target, _end_turn)
	else:
		_win.refresh()
	_win.show_reply(lines)
	_refresh()
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	if bool(result.get("scene_started", false)) or session.has_pending_event() or session.has_pending_mercy():
		_show_event()
	elif result.has("fight_view") and result.fight_view is Dictionary and bool((result.fight_view as Dictionary).get("ok", false)):
		_tips.close_all()
		_fight_person = _talk_target
		_win.close_panel()
		_fight.open_fight(result.fight_view, _t("ui.map.spar_non_lethal_foreseen_fight"))


func _on_talk_done(result: Dictionary) -> void:
	_open_person(_talk_target, _end_turn)
	_win.refresh()
	_win.show_reply(Array(result.get("lines", [])))
	_refresh()
	consume_newly_earned_achievements(result)


func _people_lines(place_id: String) -> Array:
	var lines: Array = [_t("ui.map.person_cards_are_not_in_the_greybox_yet"), ""]
	for x in GameQuery.people_met_at(session, place_id):
		lines.append(str(x.line))
	return lines


## Opens the focus comparison (element 29) with [param preselect] chosen; [param travel_place] names a Travel option.
func _open_comparison(preselect: String, travel_place: String) -> void:
	if _busy() or session.has_pending_event() or session.has_pending_mercy():
		return
	if _is_ended_playthrough():
		_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
		return
	var fy: Dictionary = GameQuery.season_focus_yield(session)
	var tax_note: String = ""
	if float(fy.get("used", 0.0)) > 0.0:
		tax_note = _t("ui.map.yield_season_spent", {"p0": int(fy.get("pct", 100)), "p1": ("%.2f" % (float(fy.get("used", 0.0))))})
	var dest: String = travel_place if travel_place != "" else turn.destination_id
	var fp_all: Dictionary = GameQuery.focus_previews(session, {
		"travel_dest_id": dest,
		"closed_door_years": turn.closed_door_years,
		"retreat_recipe_id": turn.retreat_recipe_id,
	})
	var fp_map: Dictionary = Dictionary(fp_all.get("focuses", {}))
	var rb_of := func(fname: String) -> String:
		return str(Dictionary(fp_map.get(fname, {})).get("risk_band", ""))
	var opts: Array = [{"id": TurnController.FOCUS_CULTIVATE, "label": _t("ui.map.cultivate"), "note": _t("ui.map.one_season_here") + tax_note, "enabled": true, "risk_band": rb_of.call("Cultivate")}]
	opts.append({"id": TurnController.FOCUS_EXPLORE, "label": _t("ui.map.explore"), "note": _t("ui.map.search_this_place_for_a_season") + tax_note, "enabled": true, "risk_band": rb_of.call("Explore")})
	var work: bool = Advisor.can_work_here(session)
	opts.append({"id": TurnController.FOCUS_MISSION, "label": _t("ui.map.mission"), "note": _t("ui.map.a_mission_or_bounty_here") + tax_note, "enabled": work, "risk_band": rb_of.call("Mission"),
		"reason": _t("ui.map.no_work_here_go_to_your_sect_s_headquarters")})
	if dest != "":
		var rec: Dictionary = GameQuery.place(session, dest)
		var what: Array = []
		if bool(rec.get("market", false)):
			what.append(_t("ui.map.market_2"))
		if str(rec.get("sect_id", "")) != "":
			what.append(_t("ui.map.sect_2"))
		if bool(rec.get("bounties", false)):
			what.append(_t("ui.map.bounties"))
		var travel_note: String = ", ".join(what)
		if tax_note != "":
			travel_note = (travel_note + tax_note) if travel_note != "" else tax_note.strip_edges()
		var tp_pouch: Dictionary = GameQuery.talisman_pouch(session)
		var held_u: Dictionary = Dictionary(tp_pouch.get("held_utilities", {}))
		var util_t: Dictionary = Dictionary(tp_pouch.get("utility_toggles", {}))
		var tr_t: Dictionary = Dictionary(util_t.get("travel", {}))
		var travel_opt: Dictionary = {
			"id": TurnController.FOCUS_TRAVEL + ":" + dest,
			"label": _t("ui.map.travel_to") + " " + str(rec.get("name", dest)),
			"note": travel_note,
			"enabled": true,
			"risk_band": rb_of.call("Travel"),
		}
		if int(held_u.get("suc_dia", 0)) > 0 or int(held_u.get("an_than", 0)) > 0:
			travel_opt["travel_talismans"] = {
				"held_suc_dia": int(held_u.get("suc_dia", 0)),
				"held_an_than": int(held_u.get("an_than", 0)),
				"suc_dia_on": bool(tr_t.get("suc_dia", false)),
				"an_than_on": bool(tr_t.get("an_than", false)),
				"is_teleport_array": bool(rec.get("teleport_array", false)),
				"base_seasons": float(rec.get("travel_seasons", 1.5)),
				"base_stretches": int(rec.get("travel_stretches", 3)),
				"base_hazard_pct": float(rec.get("travel_hazard_pct", 25.0)),
				"locked": _has_blocking_event(),
			}
		opts.append(travel_opt)
	var cd_fp: Dictionary = Dictionary(fp_map.get("ClosedDoor", {}))
	var cd_can: Dictionary = Dictionary(cd_fp.get("can_do", {}))
	opts.append({
		"id": TurnController.FOCUS_CLOSED_DOOR,
		"label": _t("ui.map.closed_door_retreat_yr", {"p0": turn.closed_door_years}),
		"note": _t("ui.map.multi_season_seclusion_pauses_on_stops_or_es") + tax_note,
		"enabled": bool(cd_can.get("ok", true)),
		"reason": str(cd_can.get("reason", _t("ui.map.must_be_at_home_or_your_sect_with_enough_lif"))),
		"risk_band": rb_of.call("ClosedDoor"),
	})
	var ripe_prev: Dictionary = GameQuery.retreat_until_ripe_preview(session, turn.retreat_recipe_id)
	var ripe_ok: bool = bool(ripe_prev.get("ok", false))
	opts.append({
		"id": TurnController.FOCUS_RETREAT_UNTIL_RIPE,
		"label": _t("ui.map.retreat_until_ripe"),
		"note": _t("ui.map.stepped_retreat_until_herbs_ripen_seasons", {"p0": int(ripe_prev.get("seasons_spent", 0))}) if ripe_ok else _t("ui.map.requires_planted_herbs_in_your_spirit_field"),
		"enabled": ripe_ok,
		"reason": str(ripe_prev.get("reason", _t("ui.map.no_ripening_herb_batch_planned_in_your_spiri"))),
		"risk_band": rb_of.call("RetreatUntilRipe"),
		"retreat_preview": ripe_prev,
	})
	var fy_pct: int = int(fy.get("pct", 100))
	var draw_ok: bool = fy_pct >= 50
	opts.append({
		"id": "draw_talisman_open",
		"label": _t("ui.map.draw_talismans"),
		"note": _t("ui.map.open_talisman_workshop_tab_1") + tax_note,
		"enabled": draw_ok,
		"reason": _t("ui.map.requires_at_least_50_season_focus_remaining"),
		"risk_band": rb_of.call("Talisman"),
	})
	var p_realm: int = int(StateSnapshot.take(session).get("realm_index", 0))
	opts.append({
		"id": "seal_phu_bao_open",
		"label": _t("ui.map.seal_talisman_treasure"),
		"note": _t("ui.map.open_talisman_workshop_tab_3_multi_season") if p_realm >= 2 else _t("ui.map.locked_below_core_formation_inspect_unlock_c"),
		"enabled": true,
	})
	var pre: String = preselect
	if preselect == TurnController.FOCUS_TRAVEL and dest != "":
		pre = TurnController.FOCUS_TRAVEL + ":" + dest
	turn.window_open = true
	_comparison.open(opts, pre, turn.check_focus_reason)
	_refresh_turn_button()


func _on_comparison_confirmed(option_id: String) -> void:
	_acknowledge_check_focus()
	if option_id == "draw_talisman_open":
		_on_comparison_closed()
		_open_full("talismans", "tab:0|return:map")
		return
	if option_id == "seal_phu_bao_open":
		_on_comparison_closed()
		_open_full("talismans", "tab:2|return:map")
		return
	if option_id.begins_with(TurnController.FOCUS_TRAVEL + ":"):
		var dest: String = option_id.substr(TurnController.FOCUS_TRAVEL.length() + 1)
		turn.choose_travel(dest, str(GameQuery.place(session, dest).get("name", dest)))
	else:
		match option_id:
			TurnController.FOCUS_EXPLORE:
				turn.choose_explore()
			TurnController.FOCUS_MISSION:
				turn.choose_mission()
			TurnController.FOCUS_CLOSED_DOOR:
				turn.choose_closed_door(turn.closed_door_years)
			TurnController.FOCUS_RETREAT_UNTIL_RIPE:
				turn.choose_retreat_until_ripe(turn.retreat_recipe_id, turn.retreat_recipe_label)
			_:
				turn.choose_cultivate()
	_on_comparison_closed()


func _on_comparison_closed() -> void:
	turn.window_open = false
	_refresh()
	_end_turn.grab_focus()


func _try_end_turn() -> void:
	if session == null or _job.is_running():
		return
	if _is_ended_playthrough():
		_turn_note.text = _t("ui.map.this_life_has_ended_viewing_chronicle_and_wo")
		_turn_note.visible = true
		return
	if str(session.pending_blocker().get("kind", "none")) == "perk_pick":
		_open_perk_picker_if_pending(false)
		return
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse":
		_open_way_glimpse_if_pending(false)
		return
	if session.has_pending_mercy():
		_show_event()
		_turn_note.text = _t("ui.map.decide_whether_to_spare_or_kill_your_defeate")
		return
	var g: Dictionary = turn.gate()
	var cooldown_ms: int = int(float(_cfg.get("end_turn_cooldown", 0.5)) * 1000.0)
	if g.ok and Time.get_ticks_msec() - _last_turn_msec < cooldown_ms:
		g = {"ok": false, "reason": _t("ui.map.too_soon_after_the_last_turn")}
	if not g.ok:
		if session.has_pending_event():
			_show_event()
		elif turn.check_focus_reason != "":
			_open_comparison(turn.focus, turn.destination_id)
		_turn_note.text = g.reason
		_turn_note.visible = _turn_note.text != ""
		return
	if turn.focus == TurnController.FOCUS_CLOSED_DOOR or turn.focus == TurnController.FOCUS_RETREAT_UNTIL_RIPE:
		_start_multi_focus()
		return
	turn.resolving = true
	_tips.close_all()   # a season change closes every tooltip, locked or not
	_refresh_turn_button()
	_job_kind = "end_turn"
	_job.start(turn.end_turn)


func _on_turn_done(result: Dictionary) -> void:
	turn.resolving = false
	_last_turn_msec = Time.get_ticks_msec()
	_advance_guidance_season_counters()
	turn.after_turn(result, _here_id())
	_season_gp_events = _process_season_great_project_events(result)
	_rebuild_places()
	_refresh()
	if _active_map_mode != "":
		_set_province_mode(_active_map_mode)
	if _win.visible:
		_win.refresh()
	_audio.on_action_result("end_season", result)
	_sync_music_context()
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	var lines: Array = Array(result.get("lines", [])).duplicate()
	for gp_ev in _season_gp_events:
		var gp_line: String = _loc().render_chronicle(gp_ev)
		if gp_line != "" and not lines.has(gp_line):
			lines.append(gp_line)
	if turn.fallback_note != "":
		lines.append("")
		lines.append(turn.fallback_note)
	lines = _append_season_achievement_echo(lines)
	_centre_summary(_t("ui.map.the_season_ends"), lines)
	if bool(result.get("ok", false)) and not _is_ended_playthrough():
		_maybe_periodic_autosave()


func _centre_summary(title: String, lines: Array) -> void:
	_tips.close_all()   # a window opening over the chain closes it
	turn.window_open = true
	_summary_pending_event = session.has_pending_event() or session.has_pending_mercy()
	_centre.show_summary(title, lines)
	_attach_summary_gp_links(_season_gp_events)
	_refresh_turn_button()


func _on_centre_closed() -> void:
	turn.window_open = false
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse":
		if _open_way_glimpse_if_pending(false):
			return
	if _summary_pending_event or session.has_pending_event() or session.has_pending_mercy():
		_summary_pending_event = false
		_show_event()
		return
	_refresh()
	_end_turn.grab_focus()


func _show_event() -> void:
	if not session.has_pending_event() and not session.has_pending_mercy():
		return
	turn.window_open = true
	var ev: Dictionary = GameQuery.pending_event(session, _event_preview_override)
	var odds: Array = []
	if session.has_pending_event():
		for i in Array(ev.get("choices", [])).size():
			odds.append(Advisor.choice_odds(session, i, _event_preview_override))
	_current_event_view = ev.duplicate(true)
	_current_event_odds = odds.duplicate(true)
	_centre.show_event(ev, odds)
	_audio.play_sfx("event_open")
	if session.has_pending_event():
		_apply_guidance_event_card(ev, odds)
		_attach_event_talisman_bar(ev, GameQuery.talisman_pouch(session))
	else:
		_clear_event_talisman_bar()
	_refresh_turn_button()


## Attaches opt-in (`OFF` default) `than_hanh` / `an_than` Event Card talisman toggles onto `_centre`
## (explicitly allowed in-context during blocking events under Look-only lock; AC-4).
func _attach_event_talisman_bar(ev: Dictionary, pouch: Dictionary) -> void:
	_clear_event_talisman_bar()
	var held_u: Dictionary = Dictionary(pouch.get("held_utilities", {}))
	var held_th: int = int(held_u.get("than_hanh", 0))
	var held_at: int = int(held_u.get("an_than", 0))
	if held_th <= 0 and held_at <= 0:
		return
	var host: Control = _centre.get_node_or_null("VBoxContainer") as Control
	if host == null and _centre.get_child_count() > 0 and _centre.get_child(0) is Control:
		host = _centre.get_child(0) as Control
	if host == null:
		return
	var ev_t: Dictionary = Dictionary(Dictionary(pouch.get("utility_toggles", {})).get("event", {}))
	var bar := PanelContainer.new()
	bar.name = "EventTalismanBar"
	bar.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#E5D7B4"), Color("#B08D57"), 1, 6.0, 2))
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 4)
	bar.add_child(col)
	var hdr := Label.new()
	hdr.text = _t("ui.map.event_talismans_opt_in_allowed_in_context")
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override(&"font_size", 11)
	col.add_child(hdr)
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 8)
	col.add_child(row)
	if held_th > 0:
		var th := CheckButton.new()
		th.name = "EventToggle_than_hanh"
		th.text = _t("ui.map.than_hanh_phu_flee_check", {"p0": held_th})
		th.button_pressed = bool(ev_t.get("than_hanh", false))
		th.add_theme_color_override(&"font_color", Illustrated.BONE)
		th.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
		th.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
		th.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
		TooltipLayer.set_tip(th, {"title": _t("ui.map.than_hanh_phu_event_flee"), "fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_th}), "summary": _t("ui.map.allowed_in_context_while_an_event_waits_boos")})
		th.toggled.connect(func(on: bool): _on_event_talisman_toggled("than_hanh", on))
		row.add_child(th)
	if held_at > 0:
		var at := CheckButton.new()
		at.name = "EventToggle_an_than"
		at.text = _t("ui.map.an_than_phu_calming_check", {"p0": held_at})
		at.button_pressed = bool(ev_t.get("an_than", false))
		at.add_theme_color_override(&"font_color", Illustrated.BONE)
		at.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
		at.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
		at.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
		TooltipLayer.set_tip(at, {"title": _t("ui.map.an_than_phu_event_calming"), "fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_at}), "summary": _t("ui.map.allowed_in_context_while_an_event_waits_boos_2")})
		at.toggled.connect(func(on: bool): _on_event_talisman_toggled("an_than", on))
		row.add_child(at)
	host.add_child(bar)


func _clear_event_talisman_bar() -> void:
	var old: Node = _centre.find_child("EventTalismanBar", true, false)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()


func _on_event_talisman_toggled(template_id: String, on: bool) -> void:
	if _busy():
		return
	_on_window_action("event", "toggle_utility_talisman", [{"context": "event", "template_id": template_id, "on": on}])


func _on_travel_talisman_toggled(template_id: String, on: bool) -> void:
	if _busy():
		return
	_on_window_action("travel", "toggle_utility_talisman", [{"context": "travel", "template_id": template_id, "on": on}])


func _on_fight_prep_changed(action: String, params: Variant) -> void:
	if _busy():
		return
	_on_window_action("fight_prep", action, [params])


func _on_option_chosen(index: int) -> void:
	if _job.is_running():
		return
	_clear_event_talisman_bar()
	_centre.hide_window()
	_job_kind = "choose"
	_job.start(session.run.bind(session.choose.bind(index)))


func _on_choice_done(result: Dictionary) -> void:
	turn.window_open = false
	_rebuild_places()
	_refresh()
	_audio.on_action_result("choose", result)
	_sync_music_context()
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	var lines: Array = Array(result.get("lines", [])).duplicate()
	if session.has_pending_mercy():
		var mview: Dictionary = GameQuery.pending_event(session)
		var check_line: String = ""
		var eff_lines: Array = []
		var body_parts: PackedStringArray = PackedStringArray()
		for raw_l in lines:
			var s: String = str(raw_l)
			if s.begins_with("> "):
				check_line = s.substr(2)
			elif s.begins_with("  "):
				eff_lines.append(s.strip_edges())
			elif s.strip_edges() != "":
				body_parts.append(s)
		turn.window_open = true
		_centre.show_mercy_result(
			str(mview.get("title", _t("ui.map.inh_oat_sinh_tu"))),
			check_line,
			eff_lines,
			"\n".join(body_parts) if not body_parts.is_empty() else str(mview.get("text", "")),
			mview
		)
		_refresh_turn_button()
		return
	lines = _append_season_achievement_echo(lines)
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse":
		if _open_way_glimpse_if_pending(false):
			return
	_centre_summary(_t("ui.map.outcome"), lines)


func _on_mercy_chosen(kill: bool) -> void:
	if _job.is_running():
		return
	_centre.hide_window()
	_job_kind = "mercy"
	_job.start(session.run.bind(session.choose_mercy.bind(kill)))


func _on_mercy_done(result: Dictionary) -> void:
	turn.window_open = false
	_rebuild_places()
	_refresh()
	_win.refresh()
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	var m_lines: Array = _append_season_achievement_echo(Array(result.get("lines", [])))
	_centre_summary(_t("ui.map.outcome"), m_lines)


func _open_sheet() -> void:
	_open_sheet_from(_sheet_button)


## Opens the character sheet in Z6; [param opener] gets focus back when it closes.
func _open_sheet_from(opener: Control) -> void:
	_open_window("character", "", "", opener)


# --- Z6 windows (src/ui/windows/, ui_windows.json; design/ux/character-sheet.md and the later window specs) ---------

## The Z2 window buttons from ui_windows.json (hud.md element 5), after Character; unbuilt ones stay disabled.
func _setup_windows() -> void:
	_wcfg = gd.file("ui_windows")
	_init_loc_and_a11y()
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map_from_data(gd))
	_win.history_max = int(_wcfg.get("history_max", 20))
	var w_widths: Dictionary = Dictionary(_wcfg.get("widths", {})).duplicate()
	if not w_widths.has("economy"):
		w_widths["economy"] = 0.68
	_win.widths = w_widths
	for wk in ["character", "sect"]:
		if _win.window(wk) != null:
			_win.window(wk).style = _wcfg.get("illustrated", {})
	_win.default_share = float(_wcfg.get("panel_share", 0.33))
	# Player settings: a test run never reads or writes the player's file (ADR-0011 §5 unified _is_test_run)
	var test_run: bool = _is_test_run()
	_settings = PlayerSettings.new(_wcfg.get("settings", {}), "" if test_run else "user://settings.cfg")
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(_args)
	var cli_locale: String = _arg_value("--locale", "")
	var dev_locales: bool = all_args.has("--dev-locales") or cli_locale == Loc.PSEUDO_LOCALE
	var enabled_opts: Array = Array(loc.enabled_locales(dev_locales))
	_settings.set_options("locale", enabled_opts)
	_settings.change_validator = func(k: String, _v: Variant) -> Dictionary:
		if k == "locale" and _busy():
			return {"ok": false, "reason": _t("err.busy.season_resolving")}
		return {"ok": true}
	_settings.change_rejected.connect(_on_setting_change_rejected)
	_settings.changed.connect(_on_player_setting_changed)
	var boot_locale: String = ""
	if cli_locale != "" and (enabled_opts.has(cli_locale) or cli_locale == Loc.PSEUDO_LOCALE):
		boot_locale = cli_locale
	elif _settings.is_stored("locale"):
		boot_locale = str(_settings.value("locale"))
	else:
		boot_locale = PlayerSettings.detect_boot_locale(enabled_opts)
	loc.set_locale(boot_locale)
	var active_boot: String = loc.active_locale()
	_last_announced_locale = active_boot
	TranslationServer.set_locale("en" if active_boot == Loc.PSEUDO_LOCALE else active_boot)
	if not loc.locale_changed.is_connected(_on_locale_changed):
		loc.locale_changed.connect(_on_locale_changed)
	_sync_hud_chrome_locale()
	_menu.configure(_wcfg)
	_menu.loc = loc
	_menu.settings = _settings
	_menu.refresh_locale()
	var audio_cfg: Dictionary = gd.file("audio_config") if (gd != null and gd.registry != null and gd.registry.has_file("audio_config")) else {}
	_audio.configure(audio_cfg, _settings)
	if not _audio.music_track_started.is_connected(_on_music_track_started):
		_audio.music_track_started.connect(_on_music_track_started)
	_full.refresh_locale()
	_win.refresh_locale()
	_hint_banner.refresh_locale()
	_alert_row.refresh_locale()
	_toast_stack.refresh_locale()
	_apply_settings.call_deferred()
	for c in _z2_box.get_children():
		if c != _sheet_button:
			_z2_box.remove_child(c)
			c.queue_free()
	_win_btn_meta.clear()
	for w in Array(_wcfg.get("window_buttons", {}).get("list", [])):
		var kind: String = str(w.get("kind", ""))
		var label: String = _t_dyn(str(w.get("label", kind)))
		var key_str: String = str(w.get("key", ""))
		var built: bool = bool(w.get("built", false))
		if kind == "character":
			_win_icon(_sheet_button, str(w.get("icon", "")))
			var badge_c: Control = _attach_hotkey_badge(_sheet_button, key_str)
			_win_btn_meta[kind] = {"label": label, "key": key_str, "built": true, "badge": badge_c}
			continue
		var b := Button.new()
		b.text = label + ((" (%s)" % key_str) if built and key_str != "" else "")
		if kind == "places":
			b.pressed.connect(func(): _toggle_places(b))
			_places_button = b
		elif built:
			b.pressed.connect(func(): _toggle_window(kind, b))
		else:
			b.disabled = true
			var w_reason: String = str(w.get("reason", ""))
			TooltipLayer.set_tip(b, _t_dyn(w_reason) if w_reason != "" else _t("ui.map.not_in_game_screens"))
			b.visible = _args.has("--show-unbuilt")   # dead buttons are hidden in play (weak-point review #7)
		_win_icon(b, str(w.get("icon", "")))
		var badge: Control = _attach_hotkey_badge(b, key_str if built else "")
		_win_btn_meta[kind] = {"label": label, "key": key_str, "built": built, "badge": badge}
		_win_buttons[kind] = b
		_z2_box.add_child(b)
	if not _win_buttons.has("economy"):
		var econ_lbl: String = _t("ui.map.economy")
		var econ_btn := Button.new()
		econ_btn.name = "EconomyButton"
		econ_btn.text = econ_lbl + " (E)"
		econ_btn.pressed.connect(func(): _toggle_window("economy", econ_btn))
		_win_icon(econ_btn, "res://assets/icons/trade_goods/class_ore1.png")
		var econ_badge: Control = _attach_hotkey_badge(econ_btn, "E")
		_win_btn_meta["economy"] = {"label": econ_lbl, "key": "E", "built": true, "badge": econ_badge}
		_win_buttons["economy"] = econ_btn
		_z2_box.add_child(econ_btn)
		var prov_btn: Button = _win_buttons.get("provinces", null) as Button
		if prov_btn != null and prov_btn.get_parent() == _z2_box:
			_z2_box.move_child(econ_btn, prov_btn.get_index() + 1)
	if _outliner_plate == null:
		_outliner_plate = PanelContainer.new()   # the outliner on a carved wood plate, positioned cleanly below Z2
		_outliner_plate.theme_type_variation = &"WoodPanel"
		_outliner_plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		var out_st := StyleBoxFlat.new()
		out_st.bg_color = Color("#22140D", 0.94)
		out_st.border_color = Color("#A88444")
		out_st.set_border_width_all(1)
		out_st.set_corner_radius_all(4)
		out_st.content_margin_left = 8
		out_st.content_margin_right = 8
		out_st.content_margin_top = 6
		out_st.content_margin_bottom = 6
		_outliner_plate.add_theme_stylebox_override(&"panel", out_st)
		var osc := ScrollContainer.new()
		osc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		osc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		osc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_outliner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		osc.add_child(_outliner)
		_outliner_plate.add_child(osc)
		add_child(_outliner_plate)
		move_child(_outliner_plate, _z2_box.get_index() + 1)
		_zones.append(_outliner_plate)
	_pins = OutlinerPins.new("" if test_run else "user://outliner_pins.cfg", int(_wcfg.get("outliner_pins_max", 12)))
	_dao_do_screen.cfg = _wcfg.get("dao_do", {})
	_dao_do_screen.tree = DaoDoTree.load_map(gd)   # the static v5 map, the screen's own copy (no session object)
	_dao_do_screen.way_effect_rules = _way_effect_rules_map()
	_layout_right_rail.call_deferred()


## Puts the window's painted medallion on its Z2 button, left of the label (weak-point review 2026-11-24 #7).
func _win_icon(b: Button, path: String) -> void:
	if path == "":
		return
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else EconomyWindow.load_icon_texture(path)
	if tex == null:
		return
	b.icon = tex
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 26)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT


## The window kind whose hotkey is [param key] ("" when none, or when its window is not built).
func _window_for_key(key: Key) -> String:
	for w in Array(_wcfg.get("window_buttons", {}).get("list", [])):
		if bool(w.get("built", false)) and str(w.get("key", "")) != "" and OS.find_keycode_from_string(str(w.key)) == key:
			return str(w.kind)
	if InputMap.has_action(&"ui_open_refining"):
		for ev in InputMap.action_get_events(&"ui_open_refining"):
			if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == key or (ev as InputEventKey).keycode == key):
				return "refining"
	elif key == KEY_F:
		return "refining"
	if InputMap.has_action(&"ui_open_beasts"):
		for ev in InputMap.action_get_events(&"ui_open_beasts"):
			if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == key or (ev as InputEventKey).keycode == key):
				return "beasts"
	elif key == KEY_B:
		return "beasts"
	if InputMap.has_action(&"ui_open_economy"):
		for ev in InputMap.action_get_events(&"ui_open_economy"):
			if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == key or (ev as InputEventKey).keycode == key):
				return "economy"
	elif key == KEY_E:
		return "economy"
	return ""


## Opens window [param kind] (scrolled to [param section]) in the host; [param opener] gets focus back on close.
func _open_window(kind: String, subject: String = "", section: String = "", opener: Control = null) -> void:
	if _busy():
		return
	if _full.visible and opener is ResourceBox:
		return   # on a full screen the top bar's boxes are tooltip-only (hud.md Resource box)
	var inv: InventoryWindow = _win.window("inventory") as InventoryWindow
	if inv != null:
		inv.cfg = _wcfg
	var rel: RelationshipsWindow = _win.window("relationships") as RelationshipsWindow
	if rel != null:
		rel.cfg = _wcfg
	var rk: RankingsWindow = _win.window("rankings") as RankingsWindow
	if rk != null:
		rk.cfg = _wcfg
		rk.realm_names = gd.realms().map(func(r): return str(r.get("name", "")))
	var cx: CodexWindow = _win.window("codex") as CodexWindow
	if cx != null:
		cx.cfg = _wcfg
	for qk in ["quests", "news", "beasts", "market", "barter", "economy"]:
		var qnw: GameWindow = _win.window(qk)
		if qnw != null and "cfg" in qnw:
			qnw.set("cfg", _wcfg)
	_sync_compact_windows(false)
	var w: CharacterWindow = _win.window("character") as CharacterWindow
	if w != null:
		w.lifespan_warn_share = float(_cfg.get("lifespan_warn_share", 0.1))
	_screen_open_id += 1
	_win.open(kind, subject, section, opener)
	_refresh_onboarding_hint()


## Syncs compact mode (< compact_width, e.g. 1280x720) to all Z6 windows (including ProvinceWindow) and PlacesPanel;
## when [param refresh_open] is true (viewport resize), rebuilds any currently open window whose compact flag flipped.
func _sync_compact_windows(refresh_open: bool = false) -> void:
	if not is_inside_tree():
		return
	var is_compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	var win_changed: bool = false
	for k in ["character", "inventory", "relationships", "rankings", "sect", "wiki", "codex", "quests", "news", "provinces", "places", "beasts", "market", "barter", "economy"]:
		var win_node: GameWindow = _win.window(k)
		if win_node != null:
			if win_node.compact != is_compact:
				win_node.compact = is_compact
				if _win.visible and _win.current_kind() == k:
					win_changed = true
	var places_changed: bool = false
	if _places != null and "compact" in _places:
		if bool(_places.get("compact")) != is_compact:
			_places.set("compact", is_compact)
			places_changed = _places.visible
	if _panel != null and "compact" in _panel:
		if bool(_panel.get("compact")) != is_compact:
			_panel.set("compact", is_compact)
	if refresh_open and session != null and not _busy():
		if win_changed:
			_win.refresh()
		if places_changed:
			_rebuild_places()
	if _win != null and _win.visible:
		_win.sync_width()
	if _full != null:
		_full.sync_width(float(_wcfg.get("compact_width", 1500)))


## The window button / hotkey: opens [param kind], or closes the host when that window is already showing.
func _toggle_window(kind: String, opener: Control) -> void:
	if _full.has_kind(kind):
		if _full.visible and _full.current() != null and _full.current().kind() == kind:
			_close_full()
		else:
			_open_full(kind)
		return
	if _win.visible and _win.current_kind() == kind:
		_win.close_panel()
	else:
		_open_window(kind, "", "", opener)


## The host's reader (ADR-0006: GameQuery copies only; nothing while a job runs).
func _read_window(kind: String, subject: String) -> Dictionary:
	if _busy():
		return {}
	match kind:
		"character":
			var cv: Dictionary = GameQuery.character(session, subject)
			if subject != "" and _pins != null and not cv.is_empty():
				cv["pinned"] = _pins.has(_world_key(), subject)
			if not cv.is_empty():
				cv = CharacterWindow.enrich_from_refining(cv, GameQuery.refining_view(session))
				if subject == "" or bool(cv.get("is_player", false)):
					cv = CharacterWindow.enrich_from_talismans(cv, GameQuery.talismans(session), GameQuery.talisman_pouch(session), GameQuery.inventory(session))
					var bn_d: Dictionary = Dictionary(Dictionary(cv.get("cultivation", {})).get("bottleneck", {}))
					if not bn_d.is_empty():
						var bt_odds: Dictionary = Advisor.breakthrough_odds(session)
						var bt_bd: Variant = bt_odds.get("breakdown", null)
						if bt_bd is Breakdown:
							var bds_copy: Dictionary = Dictionary(cv.get("breakdowns", {})).duplicate(true)
							bds_copy["breakthrough"] = (bt_bd as Breakdown).to_dict()
							cv["breakdowns"] = bds_copy
				var pdict: Dictionary = Dictionary(cv.get("person", {}))
				if bool(pdict.get("is_beast", false)):
					var bv_c: Dictionary = GameQuery.beasts(session, subject)
					for raw_b in Array(bv_c.get("beasts", [])):
						if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == subject:
							pdict["owned_by_player"] = true
							cv["person"] = pdict
							break
			return cv
		"inventory":
			var iv: Dictionary = InventoryWindow.enrich_from_refining(GameQuery.inventory(session), GameQuery.refining_view(session))
			iv = InventoryWindow.enrich_from_beasts(iv, GameQuery.beasts(session))
			iv = InventoryWindow.enrich_from_talismans(iv, GameQuery.talismans(session), GameQuery.talisman_pouch(session))
			if not iv.is_empty():
				iv["spirit_stone_format"] = _stone_format()
			return iv
		"market":
			var mv: Dictionary = GameQuery.market_view(session, subject)
			if not mv.is_empty():
				mv["spirit_stone_format"] = _stone_format()
				var aucs: Array = Array(mv.get("auctions", []))
				if not aucs.is_empty() and aucs[0] is Dictionary:
					var aid: String = str((aucs[0] as Dictionary).get("id", ""))
					if aid != "":
						mv["auction_detail"] = GameQuery.auction_view(session, aid)
			return mv
		"barter":
			var btv: Dictionary = GameQuery.barter_view(session, subject)
			if not btv.is_empty():
				btv["spirit_stone_format"] = _stone_format()
				var ch_npc: Dictionary = GameQuery.character(session, subject)
				if not ch_npc.is_empty():
					btv["npc_realm"] = str(ch_npc.get("realm_label", ""))
					btv["portrait"] = Dictionary(ch_npc.get("portrait", {})).duplicate(true)
					var p_d: Dictionary = Dictionary(ch_npc.get("person", {}))
					btv["npc_archetype"] = str(p_d.get("archetype", ""))
					var vb_d: Dictionary = Dictionary(p_d.get("verbs", {}))
					btv["npc_stones"] = int(vb_d.get("npc_stones", btv.get("cash_max", 0)))
					var tp_d: Dictionary = Dictionary(vb_d.get("trade_preview", {}))
					btv["tier1_haggled"] = bool(tp_d.get("haggled", false))
					btv["tier1_buy"] = Array(tp_d.get("shown", [])).duplicate(true)
					btv["tier1_sell"] = Array(vb_d.get("player_sellable", [])).duplicate(true)
			return btv
		"auction":
			var av: Dictionary = GameQuery.auction_view(session, subject)
			if not av.is_empty():
				av["spirit_stone_format"] = _stone_format()
				av["player_id"] = str(GameQuery.player(session).get("id", ""))
				var esc_sum: int = 0
				for raw_l in Array(av.get("lots", [])):
					if raw_l is Dictionary:
						var ld: Dictionary = raw_l as Dictionary
						if bool(ld.get("is_player_consignor", false)) and str(ld.get("status", "pending")) == "pending":
							esc_sum += int(ld.get("reserved_listing_fee", 0))
				av["locked_escrow"] = esc_sum
				var ls_a: Dictionary = Dictionary(av.get("live_state", {}))
				var b_names: Dictionary = {}
				var rich_bidders: Array = []
				for raw_b in Array(ls_a.get("bidders", [])):
					if raw_b is Dictionary:
						var bd_b: Dictionary = (raw_b as Dictionary).duplicate(true)
						var bnid: String = str(bd_b.get("npc_id", ""))
						b_names[bnid] = str(bd_b.get("name", bnid))
						var ch_b: Dictionary = GameQuery.character(session, bnid)
						if not ch_b.is_empty():
							bd_b["realm_label"] = str(ch_b.get("realm_label", ""))
							bd_b["portrait"] = Dictionary(ch_b.get("portrait", {})).duplicate(true)
							var pb_d: Dictionary = Dictionary(ch_b.get("person", {}))
							bd_b["attitude"] = int(pb_d.get("attitude", 0))
						rich_bidders.append(bd_b)
				ls_a["bidders"] = rich_bidders
				av["live_state"] = ls_a
				av["bidder_names"] = b_names
			return av
		"beasts":
			var bv: Dictionary = GameQuery.beasts(session, subject)
			if not bv.is_empty() and _pins != null:
				var pmap: Dictionary = {}
				for pid in _pins.pins(_world_key()):
					pmap[str(pid)] = true
				bv["pinned_ids"] = pmap
			return bv
		"refining":
			var rv: Dictionary = GameQuery.refining_view(session)
			if subject != "":
				rv["_deeplink"] = subject
			return rv
		"talismans":
			var tv: Dictionary = GameQuery.talismans(session)
			if subject != "":
				tv["_deeplink"] = subject
			return tv
		"relationships":
			return GameQuery.relationships(session)
		"sect":
			var sv: Dictionary = GameQuery.sect(session, subject)
			if not sv.is_empty():
				var sc_d: Dictionary = Dictionary(sv.get("sect", {}))
				if not sc_d.is_empty() and str(sc_d.get("status", "active")) == "active":
					sv["beast_hall"] = _sect_beast_hall_view(sv, sc_d)
			return sv
		"abode":
			var abv: Dictionary = GameQuery.abode(session)
			if not abv.is_empty():
				abv["plant_plan"] = GameQuery.plant_plan(session)
				abv["great_project"] = GameQuery.abode_great_project(session)
			return abv
		"dao_do":
			return GameQuery.dao_do(session)
		"wiki":   # static data only (design/ux/wiki.md): readable even while a job runs, but the host asks only when idle
			var wv: Dictionary = WikiData.view(gd, subject, _loc())
			if subject != "":   # the Contents pane beside an entry (two panes, weak-point review 2026-11-24)
				wv["nav"] = WikiData.categories(gd, _loc())
			return wv
		"provinces":   # subject: a province id, or "" for the province at the map view's centre (the Z2 button, V)
			var pid: int = int(subject) if subject != "" else _map.province_at(_map.size * 0.5)
			var pv: Dictionary = GameQuery.province(session, pid)
			if not pv.is_empty():
				var gp_list: Array = GameQuery.province_great_projects(session, pid)
				pv["great_projects"] = gp_list
				var gp_acc: Dictionary = {}
				for raw_gp in gp_list:
					if raw_gp is Dictionary:
						var gpid: String = str((raw_gp as Dictionary).get("place_id", ""))
						if gpid != "":
							gp_acc[gpid] = GameQuery.great_project_access(session, gpid)
				pv["great_project_access"] = gp_acc
			return pv
		"rankings":   # subject: "" the player's realm, "0".."4", or "top" (design/ux/rankings.md)
			return GameQuery.rankings(session, subject if subject != "" else str(StateSnapshot.take(session).get("realm_index", 0)))
		"codex":
			var cxv: Dictionary = GameQuery.codex_view(session)
			if subject != "":
				cxv["active_book"] = subject
			return cxv
		"quests":
			var qv: Dictionary = GameQuery.quests_journal(session)
			var rich_offers: Array = []
			for raw_o in Array(qv.get("offers", [])):
				if raw_o is Dictionary:
					var oid: String = str((raw_o as Dictionary).get("id", ""))
					var full_o: Dictionary = GameQuery.quest_offer_view(session, oid)
					rich_offers.append(full_o if not full_o.is_empty() else raw_o)
			qv["offers"] = rich_offers
			var rich_board: Array = []
			for raw_b in Array(qv.get("board", [])):
				if raw_b is Dictionary:
					var bid: String = str((raw_b as Dictionary).get("id", ""))
					var full_b: Dictionary = GameQuery.quest_offer_view(session, bid)
					rich_board.append(full_b if not full_b.is_empty() else raw_b)
			qv["board"] = rich_board
			if subject != "":
				qv["focus_id"] = subject
			return qv
		"news":
			return GameQuery.event_news(session)
		"economy":
			return GameQuery.economy_view(session)
		"tribulation":
			return _tribulation_view(subject)
		"succession":
			return GameQuery.succession_view(session)
	return {}


## A kind the host does not have: the places list and the map screen's own windows.
func _on_unknown_window(kind: String, subject: String, section: String) -> void:
	if _full.has_kind(kind):
		_open_full(kind, subject, section)
	elif kind == "person":
		_open_person(subject, _end_turn)   # the person window is its own Z6 panel (person.md), outside the host's history
	elif kind == "place":
		_open_place_details(subject)   # the place details panel (its own Z6 panel for now)
	elif kind == "places":
		_win.close_panel()
		_toggle_places(_places_button)
	else:
		_toast_or_note(_t("ui.map.that_window_is_not_in_the_game_screens_yet"))


## Window actions run as session jobs (ADR-0006 decisions 6-7); only these commands are allowed from a window.
func _on_window_action(_kind: String, action: String, args: Array) -> void:
	if _busy():
		return
	match action:   # the character sheet's Interact tab (another person): the map screen's own flows, not session commands
		"person_verb":
			var verb_params: Dictionary = args[2] if args.size() > 2 and args[2] is Dictionary else {}
			_on_verb(str(args[0]), str(args[1]), verb_params)
			return
		"person_pin":
			_on_pin(str(args[0]), bool(args[1]))
			return
		"person_relations":
			_open_relations_for(str(args[0]))
			return
		"person_fight":
			_open_practice_fight(str(args[0]))
			return
		"person_travel":
			_close_person()
			_open_comparison(TurnController.FOCUS_TRAVEL, str(args[0]))
			return
		"travel_place":   # a window's Visit / Travel there (the sect window's great-sect cards): the turn's travel choice
			_open_comparison(TurnController.FOCUS_TRAVEL, str(args[0]))
			return
	if _is_ended_playthrough():
		var ro_msg: String = _t("ui.map.this_life_has_ended_actions_are_disabled_in")
		_win.show_reply([ro_msg])
		_full.show_reply([ro_msg])
		return
	var act: Callable
	match action:
		"set_slot":
			act = session.set_slot.bind(str(args[0]), int(args[1]), str(args[2]), bool(args[3]))
		"set_diagram":   # the Combat tab's formation editor (Formations rules 2-4, 9)
			act = session.set_diagram.bind(str(args[0]))
		"place_diagram_art":
			act = session.place_diagram_art.bind(int(args[0]), str(args[1]))
		"set_diagram_lay":
			act = session.set_diagram_lay.bind(bool(args[0]))
		"set_diagram_preset":
			var dp_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var dp_id: String = str(args[1]) if args.size() > 1 else ""
			var dp_lay: Variant = args[2] if args.size() > 2 else null
			act = session.set_diagram_preset.bind(dp_slot, dp_id, dp_lay)
		"place_diagram_preset_art":
			var pa_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var pa_node: int = int(args[1]) if args.size() > 1 else 1
			var pa_art: String = str(args[2]) if args.size() > 2 else ""
			act = session.place_diagram_preset_art.bind(pa_slot, pa_node, pa_art)
		"set_diagram_preset_lay":
			var pl_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var pl_on: bool = bool(args[1]) if args.size() > 1 else false
			act = session.set_diagram_preset_lay.bind(pl_slot, pl_on)
		"apply_plant_plan":
			var pp_rec: String = str(args[0]) if args.size() > 0 else ""
			act = session.apply_plant_plan.bind(pp_rec)
		"raise_diagram":
			act = session.raise_diagram.bind(str(args[0]))
		"learn_sect_diagram":   # the sect window's formation teaching
			act = session.learn_sect_diagram.bind(str(args[0]))
		"breakthrough":
			if _kind != "tribulation" and bool(GameQuery.tribulation_preview(session).get("active", false)):
				_pending_bt_args = args.duplicate()
				_open_full("tribulation", "confirm")
				return
			act = session.breakthrough.bind(bool(args[0]), bool(args[1]), bool(args[2]) if args.size() > 2 else false)
		"choose_tribulation_reward":
			act = session.choose_tribulation_reward.bind(int(args[0]))
		"succeed_heir":
			var h_opts: Dictionary = Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {}
			act = session.succeed_heir.bind(str(args[0]), h_opts)
		"succeed_rebirth":
			var r_opts: Dictionary = Dictionary(args[0]) if args.size() > 0 and args[0] is Dictionary else {}
			act = session.succeed_rebirth.bind(r_opts)
		"end_playthrough":
			act = session.end_playthrough
		"equip":
			act = session.equip.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"unequip":
			act = session.unequip.bind(str(args[0]))
		"nurture":
			act = session.nurture.bind(str(args[0]))
		"attune_natal":
			act = session.attune_natal.bind(str(args[0]))
		"custom_forge":
			act = session.custom_forge.bind(str(args[0]), int(args[1]), Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"named_forge":
			act = session.named_forge.bind(str(args[0]), int(args[1]), Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"tier_raise":
			act = session.tier_raise.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"commission_tier_raise":
			act = session.commission_tier_raise.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"temper_affixes":
			act = session.temper_affixes.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"elevate_grade":
			act = session.elevate_grade.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"learn_blueprint":
			act = session.learn_blueprint.bind(str(args[0]))
		"discard_bound_artifact":
			act = session.discard_bound_artifact.bind(str(args[0]))
		"use_item":
			act = session.use_item.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"learn":
			act = session.learn.bind(str(args[0]))
		"promote":
			act = session.promote
		"join_sect":
			act = session.join_sect.bind(str(args[0]) if args.size() > 0 else "")
		"leave_sect":
			act = session.leave_sect.bind(bool(args[0]))
		"tree_choose_start":
			act = session.tree_choose_start.bind(str(args[0]))
		"raise_abode":   # the abode screen (design/ux/abode-screen.md)
			act = session.raise_abode
		"build_work":
			act = session.build_work.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"formation_build":
			act = session.formation_build.bind(str(args[0]))
		"abode_sleep":
			act = session.abode_sleep.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"take_residence":
			act = session.take_residence.bind(int(args[0]), bool(args[1]) if args.size() > 1 else false)
		"fund_building":   # the province window's Fund (Provinces rule 9, provinces-runtime Stage 8)
			act = session.fund_building.bind(str(args[0]), str(args[1]))
		"claim_abode":
			act = session.claim_abode
		"choose_mercy":
			act = session.choose_mercy.bind(bool(args[0]))
		"quest_accept":
			act = session.quest_accept.bind(str(args[0]))
		"quest_decline":
			act = session.quest_decline.bind(str(args[0]))
		"quest_abandon":
			act = session.quest_abandon.bind(str(args[0]))
		"quest_drop":
			act = session.quest_drop.bind(str(args[0]))
		"quest_deliver":
			act = session.quest_deliver.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"quest_mission":
			act = session.quest_mission.bind(str(args[0]))
		"quest_start_stage":
			act = session.quest_start_stage.bind(str(args[0]))
		"quest_ask_work":
			act = session.quest_ask_work.bind(str(args[0]))
		"toggle_beast_active":
			act = session.toggle_beast_active.bind(str(args[0]), bool(args[1]))
		"set_beast_active":
			act = session.set_beast_active.bind(str(args[0]), bool(args[1]))
		"rename_beast":
			act = session.rename_beast.bind(str(args[0]), str(args[1]))
		"release_beast":
			act = session.release_beast.bind(str(args[0]), bool(args[1]) if args.size() > 1 else true)
		"set_colony_mode":
			act = session.set_colony_mode.bind(str(args[0]), str(args[1]), bool(args[2]) if args.size() > 2 else true)
		"reorder_colony":
			act = session.reorder_colony.bind(str(args[0]), int(args[1]))
		"set_colony_deploy":
			act = session.set_colony_deploy.bind(str(args[0]), int(args[1]))
		"set_colony_breed_target":
			act = session.set_colony_breed_target.bind(str(args[0]), int(args[1]))
		"set_colony_stone_substitute":
			act = session.set_colony_stone_substitute.bind(str(args[0]), bool(args[1]))
		"cull_colony":
			act = session.cull_colony.bind(str(args[0]), int(args[1]))
		"disband_colony":
			act = session.disband_colony.bind(str(args[0]))
		"buy_sect_starter_companion":
			act = session.buy_sect_starter_companion.bind(str(args[0]), str(args[1]) if args.size() > 1 else "beast_egg", Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"hatch_beast":
			if _kind == "inventory":
				_win.close_panel()
			act = session.hatch_beast.bind(str(args[0]))
		"advance_beast":
			act = session.advance_beast.bind(str(args[0]), Array(args[1]))
		"bind_natal_beast":
			act = session.bind_natal_beast.bind(str(args[0]))
		"unbind_natal_beast":
			act = session.unbind_natal_beast.bind(str(args[0]))
		"tend_beast":
			act = session.tend_beast.bind(str(args[0]))
		"hatch_insect":
			if _kind == "inventory":
				_win.close_panel()
			act = session.hatch_insect.bind(str(args[0]))
		"evolve_swarm":
			act = session.evolve_swarm.bind(str(args[0]), Array(args[1]))
		"tree_apply":   # the Đạo Đồ plan: one tree_allocate job per mark, in order (dao-do-view.md)
			_tree_queue = Array(args[0]).duplicate()
			_tree_mastery_queue = Dictionary(args[1]).duplicate() if (args.size() > 1 and args[1] is Dictionary) else {}
			_tree_lines = []
			_next_tree_step()
			return
		"tree_step":
			act = session.tree_allocate.bind(int(args[0]), false)
		"side_tree_apply":
			act = session.side_tree_apply.bind(str(args[0]), Array(args[1]))
		"way_apply":
			act = session.way_apply.bind(str(args[0]), Array(args[1]))
		"tree_mastery_apply":
			act = session.tree_mastery_apply.bind(args[0])
		"learn_talisman_pattern":
			var pat_iid: String = str(args[0].get("item_id", "")) if (args.size() > 0 and args[0] is Dictionary) else (str(args[0]) if args.size() > 0 else "")
			act = session.learn_talisman_pattern.bind(pat_iid)
		"multi_begin":
			var mb_kind: String = str(args[0]) if args.size() > 0 else "seal_phu_bao"
			var mb_params: Dictionary = Dictionary(args[1]) if (args.size() > 1 and args[1] is Dictionary) else {}
			act = session.multi_begin.bind(mb_kind, mb_params)
		"multi_step":
			act = session.multi_step
		"multi_continue":
			act = session.multi_continue
		"multi_end":
			var me_opts: Dictionary = Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {}
			act = session.multi_end.bind(me_opts)
		"cancel_sealing_job":
			var cs_opts: Dictionary = Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {}
			act = session.cancel_sealing_job.bind(cs_opts)
		"slot_talisman":
			act = session.slot_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_talisman_guard":
			act = session.set_talisman_guard.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_phu_bao_blind_auto_arm":
			act = session.set_phu_bao_blind_auto_arm.bind(args[0] if args.size() > 0 else false)
		"set_fight_prep_talisman":
			act = session.set_fight_prep_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_phu_bao_safety_latch":
			act = session.set_phu_bao_safety_latch.bind(args[0] if args.size() > 0 else false)
		"set_fight_prep_choice":
			act = session.set_fight_prep_choice.bind(args[0] if args.size() > 0 else {})
		"set_prep_choice_preset":
			act = session.set_prep_choice_preset.bind(str(args[0]) if args.size() > 0 else "", args[1] if args.size() > 1 else null)
		"apply_advisor_prep_preset":
			act = session.apply_advisor_prep_preset.bind(args[0] if args.size() > 0 else "foreseen")
		"set_si_chosen_tag":
			act = session.set_si_chosen_tag.bind(args[0] if args.size() > 0 else "")
		"toggle_utility_talisman":
			act = session.toggle_utility_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"buy_bulk":
			act = session.buy_bulk.bind(str(args[1]) if args.size() > 1 else str(args[0]), int(args[2]) if args.size() > 2 else 1)
		"sell_bulk":
			var sb_opts: Dictionary = Dictionary(args[3]) if (args.size() > 3 and args[3] is Dictionary) else {}
			act = session.sell_bulk.bind(str(args[1]) if args.size() > 1 else str(args[0]), int(args[2]) if args.size() > 2 else 1, sb_opts)
		"sell_phu_bao_collector":
			var pb_opts: Dictionary = Dictionary(args[2]) if (args.size() > 2 and args[2] is Dictionary) else {}
			act = session.sell_phu_bao_collector.bind(str(args[1]) if args.size() > 1 else str(args[0]), pb_opts)
		"pawn_item":
			var pw_flags: Dictionary = Dictionary(args[2]) if (args.size() > 2 and args[2] is Dictionary) else {}
			act = session.pawn_item.bind(str(args[1]) if args.size() > 1 else str(args[0]), pw_flags)
		"buy_showcase":
			act = session.buy_showcase.bind(str(args[1]) if args.size() > 1 else str(args[0]), args[2] if args.size() > 2 else true)
		"consign_auction_item":
			var ca_flags: Dictionary = Dictionary(args[3]) if (args.size() > 3 and args[3] is Dictionary) else {}
			act = Callable(session, "consign_auction_item").bind(str(args[0]), str(args[1]), int(args[2]), ca_flags)
		"cancel_auction_consignment":
			act = Callable(session, "cancel_auction_consignment").bind(str(args[0]), str(args[1]))
		"auction_enter":
			act = Callable(session, "auction_enter").bind(str(args[0]))
		"auction_bid":
			act = Callable(session, "auction_bid").bind(str(args[0]), int(args[1]))
		"auction_pass":
			act = Callable(session, "auction_pass").bind(str(args[0]))
		"auction_leave":
			act = Callable(session, "auction_leave").bind(str(args[0]))
		"collect_claim_box":
			var cb_ids: Array = Array(args[1]) if args.size() > 1 else []
			act = Callable(session, "collect_claim_box").bind(str(args[0]) if args.size() > 0 else "", cb_ids)
		"appraise_barter":
			# Pure-peek off-thread GameQuery.appraise_barter on MapScreen's single BackgroundCall _job (ADR-0006):
			# token-guarded so closing BarterWindow or stepping WindowHost history discards stale results non-blockingly!
			var ap_npc: String = str(args[0]) if args.size() > 0 else ""
			var ap_pids: Array = Array(args[1]).duplicate() if args.size() > 1 else []
			var ap_nids: Array = Array(args[2]).duplicate() if args.size() > 2 else []
			_barter_appraisal_token += 1
			_barter_appraisal_active_token = _barter_appraisal_token
			_barter_appraisal_npc = ap_npc
			_barter_pending_history_refresh = false
			_tips.close_all()
			if _barter_win != null and is_instance_valid(_barter_win):
				_barter_win.set_appraising(true)
			_job_kind = "barter_appraise"
			_job.start(func() -> Dictionary:
				return GameQuery.appraise_barter(session, ap_npc, ap_pids, ap_nids))
			return
		"barter_tier1":
			var t1_npc: String = str(args[0]) if args.size() > 0 else ""
			var t1_side: String = str(args[1]) if args.size() > 1 else "buy"
			var t1_item: String = str(args[2]) if args.size() > 2 else ""
			var t1_qty: int = maxi(1, int(args[3]) if args.size() > 3 else 1)
			var t1_flags: Dictionary = Dictionary(args[4]) if (args.size() > 4 and args[4] is Dictionary) else {"confirm_natal": true}
			act = _run_barter_tier1_batch.bind(t1_npc, t1_side, t1_item, t1_qty, t1_flags)
		"commit_barter":
			var cb_npc: String = str(args[0]) if args.size() > 0 else ""
			var cb_pids: Array = Array(args[1]).duplicate() if args.size() > 1 else []
			var cb_nids: Array = Array(args[2]).duplicate() if args.size() > 2 else []
			var cb_dir: String = str(args[3]) if args.size() > 3 else ""
			var cb_amt: int = int(args[4]) if args.size() > 4 else 0
			var cb_conf: Variant = args[5] if args.size() > 5 else true
			act = session.commit_barter.bind(cb_npc, cb_pids, cb_nids, cb_dir, cb_amt, cb_conf)
		"pledge_great_project":
			var gp_pid: String = str(args[0]) if args.size() > 0 else ""
			var gp_amt: int = int(args[1]) if args.size() > 1 else 0
			act = session.pledge_great_project.bind(gp_pid, gp_amt)
		"start_great_project_work":
			# Canonical UX B1 3-arg signature: (place_id, work_mode, kind = "")
			var sw_pid: String = str(args[0]) if args.size() > 0 else ""
			var sw_mode: String = str(args[1]) if args.size() > 1 else ""
			var sw_kind: String = str(args[2]) if args.size() > 2 else ""
			act = session.start_great_project_work.bind(sw_pid, sw_mode, sw_kind)
		"commission_own_great_project":
			var cg_kind: String = str(args[0]) if args.size() > 0 else ""
			act = session.commission_own_great_project.bind(cg_kind)
		"toggle_great_project_access":
			var tg_pid: String = str(args[0]) if args.size() > 0 else ""
			var tg_on: bool = bool(args[1]) if args.size() > 1 else false
			act = session.toggle_great_project_access.bind(tg_pid, tg_on)
		_:
			push_warning("window action not allowed: " + action)
			return
	_tips.close_all()
	if _talisman_screen != null and is_instance_valid(_talisman_screen) and _full.visible and _full.current() == _talisman_screen:
		_talisman_screen.set_busy(true)
	if _beasts_win != null and is_instance_valid(_beasts_win) and _win.visible and _win.current() == _beasts_win:
		_beasts_win.call("set_busy", true)
	if _mat_picker != null and is_instance_valid(_mat_picker):
		_mat_picker.set("busy", true)
	_pre_action_snap = StateSnapshot.take(session)
	_pre_action_season_idx = int(GameQuery.clock(session).get("index", -1))
	_job_kind = "window"
	_win_action = action
	_win_args = args
	_job.start(session.run.bind(act))


## After a window's job: re-read everything, show the result in the window's reply strip; a breakthrough attempt (a
## big moment, hud.md Feedback) or a life's end also opens the centre summary with its lines.
func _on_window_action_done(result: Dictionary) -> void:
	_last_action_line = ("ok: " if bool(result.get("ok", false)) else "refused: ") + (str(Array(result.get("lines", [""]))[0]) if not Array(result.get("lines", [])).is_empty() else "")
	var done_action: String = _win_action
	if done_action == "tree_step":
		_tree_lines.append_array(Array(result.get("lines", [])))
		if bool(result.get("ok", false)) and not _tree_queue.is_empty():
			_next_tree_step()
			return
		if bool(result.get("ok", false)) and not _tree_mastery_queue.is_empty():
			var pending_m: Dictionary = _tree_mastery_queue.duplicate()
			_tree_mastery_queue.clear()
			_win_action = ""
			_on_window_action("dao_do", "tree_mastery_apply", [pending_m])
			return
		if not bool(result.get("ok", false)):
			_tree_queue.clear()   # a refused mark stops the plan (the points stay unspent from there)
			_tree_mastery_queue.clear()
		result = {"ok": result.get("ok", false), "lines": _tree_lines.slice(-3) if _tree_lines.size() > 3 else _tree_lines}
		done_action = ""
		_win_action = ""
	_win_action = ""
	_audio.on_action_result(done_action, result)
	if done_action == "pledge_great_project" and bool(result.get("ok", false)):
		_play_gp_sfx("sfx_gp_pledge")
	if not bool(result.get("ok", false)):
		_audio.play_ui("refusal")
	if _refining_screen != null and is_instance_valid(_refining_screen):
		_refining_screen.set_busy(false)
	if _talisman_screen != null and is_instance_valid(_talisman_screen):
		_talisman_screen.set_busy(false)
	if done_action == "multi_begin" and bool(result.get("ok", false)) and _full.visible and _full.current() is _TalismanScreen:
		_close_full()
		if _sealing_stop_btn.visible and not _sealing_stop_btn.disabled:
			_sealing_stop_btn.grab_focus()
	if _beasts_win != null and is_instance_valid(_beasts_win):
		_beasts_win.call("set_busy", false)
	if _mat_picker != null and is_instance_valid(_mat_picker):
		_mat_picker.set("busy", false)
	if done_action == "commit_barter" and bool(result.get("ok", false)) and _barter_win != null and is_instance_valid(_barter_win):
		_barter_win.on_barter_committed()
	if done_action == "auction_enter" and bool(result.get("ok", false)) and _win_args.size() > 0:
		_rebuild_places()
		_refresh()
		_open_full("auction", str(_win_args[0]))
		return
	if done_action == "auction_leave" and _auction_screen != null and is_instance_valid(_auction_screen) and _full.visible and _full.current() == _auction_screen:
		_rebuild_places()
		_refresh()
		_auction_screen.complete_leave(bool(result.get("ok", false)))
		return
	_rebuild_places()
	_refresh()
	_win.refresh()
	_full.refresh()
	if bool(result.get("ok", false)) and not _pre_action_snap.is_empty() and session != null and not _busy():
		var cur_sidx: int = int(GameQuery.clock(session).get("index", -1))
		if cur_sidx == _pre_action_season_idx:
			var after_snap: Dictionary = StateSnapshot.take(session)
			var act_deltas: Array = StateSnapshot.diff(_pre_action_snap, after_snap, gd, "action")
			var pushed_toast: bool = false
			for ad in act_deltas:
				if ad is Dictionary:
					var dl: String = str((ad as Dictionary).get("line", ""))
					if dl != "":
						_toast_stack.push_toast({"text": dl, "kind": "action"})
						pushed_toast = true
			if pushed_toast:
				_audio.play_ui("toast_notify")
		_pre_action_snap = {}
		_pre_action_season_idx = -1
	else:
		_pre_action_snap = {}
		_pre_action_season_idx = -1
	if done_action in ["auction_bid", "auction_pass"] and _auction_screen != null and is_instance_valid(_auction_screen) and _full.visible and _full.current() == _auction_screen:
		_auction_screen.on_step_result(done_action, result)
		_full.sync_title()
	if done_action in ["succeed_heir", "succeed_rebirth"] and bool(result.get("ok", false)):
		_season_earned_achievements.clear()
	consume_newly_earned_achievements(result)
	var lines: Array = Array(result.get("lines", [])).duplicate()
	_win.show_reply(lines)
	_full.show_reply(lines)
	if not bool(result.get("ok", false)) and _beasts_win != null and _win.visible and _win.current() == _beasts_win:
		_beasts_win.call("show_refusal", str(lines[0]) if not lines.is_empty() else _t("ui.map.action_refused"))
	for ev in Array(result.get("events", [])):
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "companion_auto_benched":
			var ab_name: String = str((ev as Dictionary).get("name", (ev as Dictionary).get("beast_name", _t("ui.fight.companion_2"))))
			_toast_or_note(_t("ui.map.auto_benched_under_beast_soul_union", {"p0": ab_name}))
	if done_action in ["custom_forge", "named_forge", "tier_raise", "commission_tier_raise", "temper_affixes", "elevate_grade", "attune_natal"] \
			and _full.visible and _full.current() is _RefiningWindow:
		var r6_res: Dictionary = result.duplicate(true)
		r6_res["action_verb"] = done_action
		var res_iid: String = str(r6_res.get("item_id", ""))
		if res_iid != "":
			var inv_now: Dictionary = GameQuery.inventory(session)
			for raw_it in Array(inv_now.get("items", [])):
				if raw_it is Dictionary and str((raw_it as Dictionary).get("id", "")) == res_iid and (raw_it as Dictionary).get("card") is Dictionary:
					r6_res["item_card"] = ((raw_it as Dictionary)["card"] as Dictionary).duplicate(true)
					break
		(_full.current() as _RefiningWindow).show_attempt_result(r6_res)
	if bool(result.get("needs_element", false)) and _win.current() is InventoryWindow:
		# a treasure that asks for an element (a Linh Căn Quả): the element chooser under its row (inventory.md)
		(_win.current() as InventoryWindow).ask_element(str(_win_args[0]), Array(result.get("options", [])), lines)
	var events: Array = Array(result.get("events", []))
	var has_tribulation: bool = events.any(func(e): return e is Dictionary and str(e.get("kind", "")) == "tribulation")
	if has_tribulation:
		_open_full("tribulation", "result")
		return
	if done_action in ["succeed_heir", "succeed_rebirth"] and bool(result.get("ok", false)):
		_seen_player = ""
		_clear_frontend_life_flags()
		_autosave_seasons_since = 0
		_close_full()
		_rebuild_places()
		_refresh()
		if _open_perk_picker_if_pending(false):
			return
		lines = _append_season_achievement_echo(lines)
		_centre_summary(_t("ui.map.a_new_life"), lines)
		return
	if done_action == "end_playthrough" and bool(result.get("ok", false)):
		_close_full()
		_refresh()
		lines = _append_season_achievement_echo(lines)
		_centre_summary(_t("ui.map.this_playthrough_has_ended"), lines)
		return
	var ended: bool = events.any(func(e): return e is Dictionary and str(e.get("kind", "")) == "life_ended")
	if ended and _needs_succession():
		_open_full("succession")
		return
	if (done_action == "breakthrough" and bool(result.get("ok", false))) or ended:
		lines = _append_season_achievement_echo(lines)
		_centre_summary(_t("ui.map.this_life_has_ended") if ended else _t("alert.breakthrough.title"), lines)
	elif session.has_pending_event() or session.has_pending_mercy():
		_show_event()
	_sync_music_context()


func _on_window_visibility() -> void:
	if _win.visible:
		_panel.close_panel()
		_places.close_panel()
		_people_list.visible = false
		_tips.close_all()
	_sync_map_blocked_rects()


## Executes [param qty] Tier-1 NPC spare-goods trade units inside a single off-thread session.run() job.
func _run_barter_tier1_batch(npc_id: String, side: String, item_id: String, qty: int, flags: Dictionary) -> Dictionary:
	var lines: Array = []
	var last_res: Dictionary = {"ok": false, "lines": [_t("ui.map.trade_failed")]}
	var completed: int = 0
	for _i in maxi(1, qty):
		var opts: Dictionary = {"trade_action": side, "item_id": item_id, "confirm_natal": bool(flags.get("confirm_natal", true))}
		var r: Dictionary = session.interact(npc_id, "trade", opts)
		last_res = r
		if not bool(r.get("ok", false)) or not bool(r.get("accepted", true)):
			if completed == 0:
				return r
			lines.append(_t("ui.map.stopped_after_unit_s", {"p0": completed, "p1": str(Array(r.get("lines", [""]))[0])}))
			break
		completed += 1
		for ln in Array(r.get("lines", [])):
			lines.append(str(ln))
	var out: Dictionary = last_res.duplicate(true)
	out["ok"] = completed > 0
	if not lines.is_empty():
		out["lines"] = lines.slice(-3) if lines.size() > 3 else lines
	return out


## Non-blocking reap of an off-thread GameQuery.appraise_barter job (ADR-0006, AC-UX-MK-02).
## Silently discards stale results if BarterWindow closed or switched NPCs mid-appraisal.
func _on_barter_appraise_done(result: Dictionary) -> void:
	var still_valid: bool = (
		_barter_appraisal_active_token == _barter_appraisal_token
		and _win.visible
		and _win.current_kind() == "barter"
		and _barter_win != null
		and is_instance_valid(_barter_win)
		and _barter_win.npc_id() == _barter_appraisal_npc
	)
	if _barter_win != null and is_instance_valid(_barter_win):
		if still_valid:
			_barter_win.apply_appraisal(result)
		else:
			_barter_win.set_appraising(false)
	if _barter_pending_history_refresh:
		_barter_pending_history_refresh = false
		if _win.visible:
			_win.refresh()


## Non-blocking invalidation of any in-flight Barter appraisal (NEVER calls BackgroundCall.finish()!).
func _invalidate_barter_appraisal(refresh_after: bool = false) -> void:
	if _job_kind == "barter_appraise" and _job.is_running():
		_barter_appraisal_token += 1
		if refresh_after:
			_barter_pending_history_refresh = true
		if _barter_win != null and is_instance_valid(_barter_win):
			_barter_win.set_appraising(false)


func _on_window_navigating_away(from_kind: String, _from_subject: String) -> void:
	if from_kind == "barter":
		_invalidate_barter_appraisal(true)


## Syncs the map's selected-province border highlight whenever a Z6 window activates via open, back, or forward.
func _on_window_shown(kind: String, subject: String) -> void:
	_audio.play_ui("window_open")
	if kind != "barter" or subject != _barter_appraisal_npc:
		_invalidate_barter_appraisal(false)
	if kind == "provinces":
		var pid: int = int(subject)
		if pid <= 0 and _win.window("provinces") != null:
			pid = int(_win.window("provinces").view.get("id", 0))
		_map.set_selected_province(pid)
	else:
		_map.set_selected_province(0)
	if kind == "news":
		_attach_news_gp_links.call_deferred()


## Clears the selected-province map highlight when the Z6 window host closes.
func _on_window_closed() -> void:
	_audio.play_ui("window_close")
	_invalidate_barter_appraisal(false)
	_map.set_selected_province(0)
	_sync_map_blocked_rects()


## Builds a carved Rosewood-and-Brass framed icon button for the top bar ("wiki" scroll/book or "menu" bars).
func _make_topbar_icon_button(icon_kind: String, tip: String) -> Button:
	var b := Button.new()
	b.text = ""
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(40, 40)
	TooltipLayer.set_tip(b, tip)
	b.accessibility_name = _t("ui.map.wiki") if icon_kind == "wiki" else _t("ui.map.game_menu")
	var base := StyleBoxFlat.new()
	base.bg_color = Color("#24150E")
	base.border_color = Color("#C9A25A")
	base.set_border_width_all(2)
	base.set_corner_radius_all(5)
	b.add_theme_stylebox_override(&"normal", base)
	var hov := base.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#392216")
	hov.border_color = Color("#F6DC8A")
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"focus", hov)
	var prs := base.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#1B100A")
	prs.border_color = Color("#E8C87A")
	b.add_theme_stylebox_override(&"pressed", prs)
	var glyph := Control.new()
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(func():
		var c: Vector2 = glyph.size * 0.5
		var lit: bool = b.is_hovered() or b.has_focus()
		var brass: Color = Color("#F6DC8A") if lit else Color("#E8D9B5")
		var trim: Color = Color("#C9A25A")
		if icon_kind == "wiki":
			# Carved open-scroll / codex emblem matching Rosewood top bar medallions.
			glyph.draw_rect(Rect2(c + Vector2(-9, -7), Vector2(8, 14)), Color("#3B2418"))
			glyph.draw_rect(Rect2(c + Vector2(1, -7), Vector2(8, 14)), Color("#3B2418"))
			glyph.draw_rect(Rect2(c + Vector2(-9, -7), Vector2(8, 14)), brass, false, 1.5)
			glyph.draw_rect(Rect2(c + Vector2(1, -7), Vector2(8, 14)), brass, false, 1.5)
			glyph.draw_line(c + Vector2(0, -8), c + Vector2(0, 8), trim, 1.6, true)
			for dy in [-3.0, 0.5, 4.0]:
				glyph.draw_line(c + Vector2(-7, dy), c + Vector2(-3, dy), trim, 1.2)
				glyph.draw_line(c + Vector2(3, dy), c + Vector2(7, dy), trim, 1.2)
		else:
			# Three carved brass bars with diamond end-caps for the game menu.
			for dy in [-6.0, 0.0, 6.0]:
				glyph.draw_line(c + Vector2(-8.5, dy), c + Vector2(8.5, dy), brass, 2.2, true)
				glyph.draw_circle(c + Vector2(-9.5, dy), 1.5, trim, true, -1.0, true)
				glyph.draw_circle(c + Vector2(9.5, dy), 1.5, trim, true, -1.0, true))
	b.mouse_entered.connect(glyph.queue_redraw)
	b.mouse_exited.connect(glyph.queue_redraw)
	b.focus_entered.connect(glyph.queue_redraw)
	b.focus_exited.connect(glyph.queue_redraw)
	b.add_child(glyph)
	return b


## Styles a bottom Z4 toolbar button so active map modes and toggles show a crisp lit antique-brass border & fill.
func _style_z4_button(b: Button, is_toggle: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#24160F")
	norm.border_color = Color("#876738")
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = 9
	norm.content_margin_right = 9
	norm.content_margin_top = 5
	norm.content_margin_bottom = 5
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#362116")
	hov.border_color = Color("#DFB967")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#422819") if is_toggle else Color("#1C100B")
	prs.border_color = Color("#F6DC8A")
	prs.set_border_width_all(2 if is_toggle else 1)
	if is_toggle:
		prs.border_width_bottom = 3
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", prs)
	b.add_theme_color_override(&"font_color", Color("#E8D9B5"))
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF5D6"))


## Centres Z4 along the bottom edge while keeping at least a 16 px clear gap from Z3 (left) and Z5 End Turn (right).
func _layout_bottom_toolbar() -> void:
	if not is_inside_tree():
		return
	var vw: float = get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var z4_w: float = _z4.get_combined_minimum_size().x
	if z4_w <= 0.0:
		return
	var min_x: float = _z3.offset_right + 16.0
	var max_x: float = vw + _z5.offset_left - 16.0
	var left_x: float = (vw - z4_w) * 0.5
	if left_x + z4_w > max_x:
		left_x = max_x - z4_w
	if left_x < min_x:
		left_x = min_x
	_z4.offset_left = left_x
	_z4.offset_right = left_x + z4_w
	_z4.offset_top = -54.0
	_z4.offset_bottom = -16.0
	if _mode_legend != null and _mode_legend.visible:
		var leg_sz: Vector2 = _mode_legend.get_combined_minimum_size()
		var leg_w: float = maxf(120.0, leg_sz.x)
		var leg_h: float = maxf(24.0, leg_sz.y)
		var leg_x: float = left_x + (z4_w - leg_w) * 0.5
		if leg_x + leg_w > max_x:
			leg_x = max_x - leg_w
		if leg_x < min_x:
			leg_x = min_x
		_mode_legend.offset_left = leg_x
		_mode_legend.offset_right = leg_x + leg_w
		_mode_legend.offset_bottom = _z4.offset_top - 6.0
		_mode_legend.offset_top = _mode_legend.offset_bottom - leg_h
	if _hint_banner != null and _hint_banner.visible:
		var max_hw: float = maxf(280.0, minf(760.0, max_x - min_x))
		_hint_banner.custom_minimum_size.x = minf(max_hw, 640.0)
		var h_sz: Vector2 = _hint_banner.get_combined_minimum_size()
		var hw: float = clampf(maxf(h_sz.x, minf(max_hw, 640.0)), 280.0, max_hw)
		var hh: float = maxf(38.0, h_sz.y)
		var hx: float = left_x + (z4_w - hw) * 0.5
		hx = clampf(hx, maxf(16.0, min_x), maxf(16.0, minf(vw - hw - 16.0, max_x - hw)))
		var hb: float = (_mode_legend.offset_top - 6.0) if (_mode_legend != null and _mode_legend.visible) else (_z4.offset_top - 6.0)
		_hint_banner.offset_left = hx
		_hint_banner.offset_right = hx + hw
		_hint_banner.offset_bottom = hb
		_hint_banner.offset_top = hb - hh
	if _gp_banner != null and _gp_banner.visible:
		var max_bw: float = maxf(320.0, minf(760.0, max_x - min_x))
		var target_bw: float = clampf(minf(max_bw, 660.0), 320.0, max_bw)
		_gp_banner.custom_minimum_size = Vector2(target_bw, 0.0)
		_gp_banner_label.custom_minimum_size.x = maxf(180.0, target_bw - 260.0)
		var b_sz: Vector2 = _gp_banner.get_combined_minimum_size()
		var bw: float = clampf(maxf(b_sz.x, target_bw), 320.0, max_bw)
		var bh: float = clampf(b_sz.y, 44.0, 68.0)
		var bx: float = left_x + (z4_w - bw) * 0.5
		bx = clampf(bx, maxf(16.0, min_x), maxf(16.0, minf(vw - bw - 16.0, max_x - bw)))
		var bb: float = (_hint_banner.offset_top - 6.0) if (_hint_banner != null and _hint_banner.visible) else ((_mode_legend.offset_top - 6.0) if (_mode_legend != null and _mode_legend.visible) else (_z4.offset_top - 8.0))
		_gp_banner.offset_left = bx
		_gp_banner.offset_right = bx + bw
		_gp_banner.offset_bottom = bb
		_gp_banner.offset_top = bb - bh
	if _toast_stack != null:
		var is_compact_hud: bool = vw < float(Array(_cfg.get("compact_below", [1600, 900]))[0])
		_toast_stack.compact = is_compact_hud
		var tw: float = _toast_stack.card_width()
		var tx: float = left_x + (z4_w - tw) * 0.5
		tx = clampf(tx, maxf(16.0, min_x), maxf(16.0, minf(vw - tw - 16.0, max_x - tw)))
		var tb: float = (_gp_banner.offset_top - 8.0) if (_gp_banner != null and _gp_banner.visible) else ((_hint_banner.offset_top - 8.0) if (_hint_banner != null and _hint_banner.visible) else ((_mode_legend.offset_top - 8.0) if (_mode_legend != null and _mode_legend.visible) else (_z4.offset_top - 10.0)))
		_toast_stack.offset_left = tx
		_toast_stack.offset_right = tx + tw
		_toast_stack.offset_bottom = tb
		_toast_stack.offset_top = tb
	_sync_map_blocked_rects()


## Attaches a compact bottom-right hotkey badge pill to Z2 button [param b] (shown in compact icon-rail mode).
func _attach_hotkey_badge(b: Button, key_str: String) -> Control:
	var old: Node = b.get_node_or_null("HotkeyBadge")
	if old != null:
		b.remove_child(old)
		old.queue_free()
	var pill := PanelContainer.new()
	pill.name = "HotkeyBadge"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pill.offset_right = -2
	pill.offset_bottom = -2
	pill.offset_left = -18
	pill.offset_top = -15
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#160D08", 0.92)
	st.border_color = Color("#A88444")
	st.set_border_width_all(1)
	st.set_corner_radius_all(2)
	st.content_margin_left = 3
	st.content_margin_right = 3
	st.content_margin_top = 0
	st.content_margin_bottom = 0
	pill.add_theme_stylebox_override(&"panel", st)
	var lbl := Label.new()
	lbl.text = key_str
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color("#F6DC8A"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	pill.visible = false
	b.add_child(pill)
	return pill


## Styles a Z2 navigation rail button for either compact carved brass-medallion icon rail or crisp full rail.
func _style_z2_button(b: Button, compact_icon: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#24150E", 0.95)
	norm.border_color = Color("#B68F48") if compact_icon else Color("#8C6A36")
	norm.set_border_width_all(2 if compact_icon else 1)
	norm.set_corner_radius_all(5 if compact_icon else 3)
	norm.content_margin_left = 4 if compact_icon else 8
	norm.content_margin_right = 4 if compact_icon else 8
	norm.content_margin_top = 4
	norm.content_margin_bottom = 4
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#392216", 0.98)
	hov.border_color = Color("#F6DC8A")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#1B100A", 0.98)
	prs.border_color = Color("#DFB967")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"focus", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_color_override(&"font_color", Color("#EDE0C2"))
	b.add_theme_color_override(&"font_hover_color", Color("#FFF4D4"))


## Switches the right navigation rail between a sleek 56px brass-medallion icon rail (< 1500px) and a crisp 220px
## labelled rail (>= 1500px), positions the Outliner cleanly below it, and pushes exact HUD safe insets to MapView.
func _layout_right_rail() -> void:
	if not is_inside_tree() or _z2_box == null:
		return
	var vw: float = get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var compact_w: float = float(_wcfg.get("compact_width", 1500))
	var compact_rail: bool = vw < compact_w
	_rail_compact = compact_rail
	var cols_n: int = 2 if compact_rail else 1
	var btn_w: float = 52.0 if compact_rail else 220.0
	var btn_h: float = 38.0 if compact_rail else 34.0
	var sep: int = 3 if compact_rail else 4
	var rail_w: float = (btn_w * float(cols_n) + float(sep) * float(cols_n - 1)) if compact_rail else btn_w
	_z2_box.columns = cols_n
	_z2_box.add_theme_constant_override("h_separation", sep)
	_z2_box.add_theme_constant_override("v_separation", sep)
	_z2_box.offset_right = -16.0
	_z2_box.offset_left = -16.0 - rail_w
	_z2_box.offset_top = BAR_TOP + _bar_h + (16.0 if compact_rail else 18.0)
	var visible_btns: int = 0
	for kind in _win_buttons:
		var b: Button = _win_buttons[kind]
		var meta: Dictionary = _win_btn_meta.get(kind, {})
		var label: String = str(meta.get("label", kind))
		var key_str: String = str(meta.get("key", ""))
		var built: bool = bool(meta.get("built", true))
		var badge: Control = meta.get("badge", null) as Control
		_style_z2_button(b, compact_rail)
		if compact_rail:
			b.text = ""
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.custom_minimum_size = Vector2(btn_w, btn_h)
			b.add_theme_constant_override("icon_max_width", 26)
			var tip_txt: String = ("%s (%s)" % [label, key_str]) if key_str != "" else label
			if built:
				TooltipLayer.set_tip(b, tip_txt)
			b.accessibility_name = tip_txt
			if badge != null:
				badge.visible = built and key_str != ""
		else:
			b.text = label + ((" (%s)" % key_str) if built and key_str != "" else "")
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(btn_w, btn_h)
			b.add_theme_constant_override("icon_max_width", 24)
			if built:
				TooltipLayer.set_tip(b, "")
			if badge != null:
				badge.visible = false
		if b.visible:
			visible_btns += 1
	var rows_n: int = int(ceil(float(visible_btns) / float(cols_n))) if visible_btns > 0 else 0
	var rail_h: float = float(rows_n) * btn_h + float(maxi(0, rows_n - 1)) * float(sep)
	_z2_box.offset_bottom = _z2_box.offset_top + rail_h
	if _outliner_plate != null:
		var out_w: float = 228.0 if (not compact_rail or _outliner.is_open()) else 108.0
		_outliner_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_outliner_plate.grow_vertical = Control.GROW_DIRECTION_END
		_outliner_plate.offset_right = -16.0
		_outliner_plate.offset_left = -16.0 - out_w
		_outliner_plate.offset_top = _z2_box.offset_bottom + 6.0
		var vh: float = get_viewport_rect().size.y
		var z5_h: float = _z5.size.y if (_z5 != null and _z5.size.y > 0.0) else 108.0
		var z5_top_lim: float = (vh - maxf(132.0, z5_h + 24.0)) if vh > 0.0 else 480.0
		var avail_h: float = maxf(0.0, z5_top_lim - _outliner_plate.offset_top) if vh > 0.0 else 480.0
		var content_h: float = maxf(_outliner_plate.get_combined_minimum_size().y, _outliner.get_combined_minimum_size().y + 14.0)
		var out_h: float = minf(content_h, avail_h)
		_outliner_plate.offset_bottom = _outliner_plate.offset_top + out_h
	_update_map_safe_margins()
	_sync_map_blocked_rects()


## Sends exact HUD safe insets (top bar + cartouche overhang, right nav rail, bottom toolbar, left margin) to MapView
## so continent fit zoom keeps Băng Tâm Các clear below Z1 and the eastern coast clear of the right rail.
func _update_map_safe_margins() -> void:
	if _map == null:
		return
	var top_m: float = BAR_TOP + _bar_h + float(_cfg.get("cartouche_overhang", 12)) + 6.0
	var right_m: float = (107.0 if _rail_compact else 220.0) + 16.0 + 8.0
	var bottom_m: float = 54.0 + 10.0
	var left_m: float = 16.0
	_map.set_safe_margins(left_m, top_m, right_m, bottom_m)


## Polishes Z5 End Turn card with carved Rosewood-and-Brass corner trim, sleek Focus dropdown, and bevelled cinnabar seal.
func _style_z5_end_turn() -> void:
	var card := StyleBoxFlat.new()
	card.bg_color = Color("#22140D", 0.96)
	card.border_color = Color("#C9A25A")
	card.set_border_width_all(2)
	card.set_corner_radius_all(4)
	card.content_margin_left = 10
	card.content_margin_right = 10
	card.content_margin_top = 8
	card.content_margin_bottom = 8
	card.shadow_color = Color(0.05, 0.03, 0.02, 0.62)
	card.shadow_size = 8
	_z5.add_theme_stylebox_override(&"panel", card)
	if _z5.get_node_or_null("CornerTrim") == null:
		var trim := Control.new()
		trim.name = "CornerTrim"
		trim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trim.draw.connect(func():
			var r := Rect2(Vector2.ZERO, trim.size)
			if r.size.x < 24.0 or r.size.y < 24.0:
				return
			# Subtle inner antique-brass hairline inset
			trim.draw_rect(r.grow(-4.0), Color("#C9A25A", 0.28), false, 1.0)
			# Carved brass corner L-brackets
			var col := Color("#E8C87A", 0.92)
			var arm: float = 10.0
			var m: float = 3.0
			for pt in [
				[Vector2(m, m), Vector2(m + arm, m), Vector2(m, m + arm)],
				[Vector2(r.size.x - m, m), Vector2(r.size.x - m - arm, m), Vector2(r.size.x - m, m + arm)],
				[Vector2(m, r.size.y - m), Vector2(m + arm, r.size.y - m), Vector2(m, r.size.y - m - arm)],
				[Vector2(r.size.x - m, r.size.y - m), Vector2(r.size.x - m - arm, r.size.y - m), Vector2(r.size.x - m, r.size.y - m - arm)],
			]:
				trim.draw_line(pt[0], pt[1], col, 1.8)
				trim.draw_line(pt[0], pt[2], col, 1.8))
		_z5.add_child(trim)
	# Sleek Focus selector dropdown
	var foc_norm := StyleBoxFlat.new()
	foc_norm.bg_color = Color("#180F0A", 0.95)
	foc_norm.border_color = Color("#8C6A36")
	foc_norm.set_border_width_all(1)
	foc_norm.set_corner_radius_all(3)
	foc_norm.content_margin_left = 10
	foc_norm.content_margin_right = 10
	foc_norm.content_margin_top = 5
	foc_norm.content_margin_bottom = 5
	var foc_hov := foc_norm.duplicate() as StyleBoxFlat
	foc_hov.bg_color = Color("#2D1B12")
	foc_hov.border_color = Color("#E8C87A")
	_focus.add_theme_stylebox_override(&"normal", foc_norm)
	_focus.add_theme_stylebox_override(&"hover", foc_hov)
	_focus.add_theme_stylebox_override(&"focus", foc_hov)
	_focus.add_theme_stylebox_override(&"pressed", foc_norm)
	_focus.add_theme_color_override(&"font_color", Color("#EDE0C2"))
	_focus.add_theme_color_override(&"font_hover_color", Color("#FFF4D4"))
	_focus.add_theme_font_size_override("font_size", 14)
	# Tactile cinnabar seal button with subtle inner bevel highlight & shadow
	var seal_norm := StyleBoxFlat.new()
	seal_norm.bg_color = Color("#8A1A1C")
	seal_norm.border_color = Color("#DFB967")
	seal_norm.set_border_width_all(2)
	seal_norm.set_corner_radius_all(3)
	seal_norm.shadow_color = Color(0.06, 0.02, 0.02, 0.55)
	seal_norm.shadow_size = 3
	var seal_hov := seal_norm.duplicate() as StyleBoxFlat
	seal_hov.bg_color = Color("#A32225")
	seal_hov.border_color = Color("#F6DC8A")
	var seal_prs := seal_norm.duplicate() as StyleBoxFlat
	seal_prs.bg_color = Color("#6B1214")
	seal_prs.border_color = Color("#C9A25A")
	_end_turn.add_theme_stylebox_override(&"normal", seal_norm)
	_end_turn.add_theme_stylebox_override(&"hover", seal_hov)
	_end_turn.add_theme_stylebox_override(&"focus", seal_hov)
	_end_turn.add_theme_stylebox_override(&"pressed", seal_prs)
	_end_turn.add_theme_color_override(&"font_color", Color("#F6EFE0"))
	_end_turn.add_theme_color_override(&"font_hover_color", Color("#FFF9EA"))
	if _end_turn.get_node_or_null("SealBevel") == null:
		var bevel := Control.new()
		bevel.name = "SealBevel"
		bevel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bevel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bevel.draw.connect(func():
			var s: Vector2 = bevel.size
			if s.x < 16.0 or s.y < 16.0:
				return
			# Subtle top/left warm inner highlight + bottom/right deep shadow for tactile wax-seal bevel
			bevel.draw_line(Vector2(3, 3), Vector2(s.x - 3, 3), Color(1.0, 0.90, 0.68, 0.30), 1.0)
			bevel.draw_line(Vector2(3, 3), Vector2(3, s.y - 3), Color(1.0, 0.90, 0.68, 0.22), 1.0)
			bevel.draw_line(Vector2(3, s.y - 3), Vector2(s.x - 3, s.y - 3), Color(0.14, 0.02, 0.02, 0.50), 1.2)
			bevel.draw_line(Vector2(s.x - 3, 3), Vector2(s.x - 3, s.y - 3), Color(0.14, 0.02, 0.02, 0.38), 1.2))
		_end_turn.add_child(bevel)


## A short note for a request the screen cannot answer yet (the toast stack is not built: the turn note shows it).
func _toast_or_note(text: String) -> void:
	_turn_note.text = text
	_turn_note.visible = text != ""
	if text != "":
		_audio.play_ui("refusal")


# --- Game menu, saves and settings (design/ux/game-menu.md) --------------------------------------------------------

## The player setting single-letter window hotkeys (hud.md: Q and V always stay on).
func _letter_hotkeys() -> bool:
	return _settings == null or bool(_settings.value("letter_hotkeys"))


## Initializes the dependency-injected [Loc] runtime, binds it to all child UI components, and mounts
## the hidden Godot 4.7.1 AccessKit [constant AccessibilityServer.LIVE_POLITE] live region.
func _init_loc_and_a11y() -> void:
	if loc == null:
		var l10n_cfg: Dictionary = gd.file("l10n_config") if (gd != null and gd.registry != null and gd.registry.has_file("l10n_config")) else {}
		loc = Loc.new(l10n_cfg, null, Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	HudReadouts.set_active_loc(loc)
	_win.set_loc(loc)
	_full.set_loc(loc)
	_menu.loc = loc
	_tips.loc = loc
	_toast_stack.loc = loc
	_alert_row.loc = loc
	_hint_banner.loc = loc
	_centre.loc = loc
	_places.loc = loc
	_map.loc = loc
	_outliner.loc = loc
	_comparison.loc = loc
	_fight.loc = loc
	_panel.loc = loc
	if _mat_picker != null:
		_mat_picker.set("loc", loc)
	if _perk_picker != null:
		_perk_picker.set("loc", loc)
	if _way_glimpse_modal != null:
		_way_glimpse_modal.set("loc", loc)
	if turn != null:
		turn.loc = loc
	if _a11y_live_region == null:
		_a11y_live_region = Label.new()
		_a11y_live_region.name = "A11yLiveRegion"
		_a11y_live_region.accessibility_live = AccessibilityServer.LIVE_POLITE
		_a11y_live_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_a11y_live_region.focus_mode = Control.FOCUS_NONE
		_a11y_live_region.modulate.a = 0.0
		_a11y_live_region.position = Vector2(-10000.0, -10000.0)
		_a11y_live_region.custom_minimum_size = Vector2(1.0, 1.0)
		add_child(_a11y_live_region)


## Announces [param text] politely through the hidden Godot 4.7.1 AccessKit live region.
func _announce_polite(text: String) -> void:
	if _a11y_live_region != null and is_instance_valid(_a11y_live_region) and not text.is_empty():
		_a11y_live_region.text = text


func _on_setting_change_rejected(key: String, _val: Variant, reason: String) -> void:
	if key == "locale" and not reason.is_empty():
		_toast_or_note(reason)
		if _menu != null and _menu.visible:
			_menu.show_status(reason)


func _on_player_setting_changed(key: String, val: Variant) -> void:
	if key == "locale":
		var target_locale: String = str(val)
		if _busy():
			var busy_msg: String = _t("err.busy.season_resolving")
			_on_setting_change_rejected("locale", target_locale, busy_msg)
			return
		if target_locale != _loc().active_locale():
			_loc().set_locale(target_locale)
		return
	_apply_settings()


## Updates Z1 resource box names, Z2 window buttons, Z4/Z5 labels for the active locale.
func _sync_hud_chrome_locale() -> void:
	_stones.set_resource_name(_t("ui.hud.box.stones"))
	_box_life.set_resource_name(_t("ui.hud.box.lifespan"))
	_box_cult.set_resource_name(_t("ui.hud.box.cultivation"))
	_box_power.set_resource_name(_t("ui.hud.box.power"))
	_box_renown.set_resource_name(_t("ui.hud.box.renown"))
	_box_sect.set_resource_name(_t("ui.hud.box.sect"))
	_borders_button.text = _t("ui.map.borders")
	var borders_on: bool = _borders_button.button_pressed
	_borders_button.accessibility_name = _t("ui.map.borders_on") if borders_on else _t("ui.map.borders_off")
	TooltipLayer.set_tip(_borders_button, _t("ui.map.region_and_province_borders_on_the_map_a_set"))
	_names_button.text = _t("ui.map.names")
	TooltipLayer.set_tip(_names_button, _t("ui.map.show_every_village_s_name_on_the_map_off_a_v"))
	_zoom_button.text = _t("ui.map.region_view")
	for mk in _mode_buttons:
		var mb: Button = _mode_buttons[mk] as Button
		if mb != null and is_instance_valid(mb):
			mb.text = _t_dyn(str(_mode_btn_raw.get(mk, mk)))
	for w in Array(_wcfg.get("window_buttons", {}).get("list", [])):
		var kind: String = str(w.get("kind", ""))
		var label: String = _t_dyn(str(w.get("label", kind)))
		var key_str: String = str(w.get("key", ""))
		var built: bool = bool(w.get("built", false))
		if _win_btn_meta.has(kind):
			(_win_btn_meta[kind] as Dictionary)["label"] = label
		var btn: Button = _sheet_button if kind == "character" else (_win_buttons.get(kind, null) as Button)
		if btn != null and is_instance_valid(btn):
			if _rail_compact:
				btn.text = ""
				btn.accessibility_name = label
			else:
				btn.text = label + ((" (%s)" % key_str) if built and key_str != "" else "")
	var econ_btn: Button = _win_buttons.get("economy", null) as Button
	if econ_btn != null and is_instance_valid(econ_btn):
		var econ_lbl: String = _t("ui.map.economy")
		if _win_btn_meta.has("economy"):
			(_win_btn_meta["economy"] as Dictionary)["label"] = econ_lbl
		if _rail_compact:
			econ_btn.text = ""
			econ_btn.accessibility_name = econ_lbl + " (E)"
		else:
			econ_btn.text = econ_lbl + " (E)"
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		var clock: Dictionary = GameQuery.clock(session)
		var season_lbl: String = _loc().fmt.season_name(int(clock.get("season", 0)))
		_season.text = _t("ui.map.year", {"p0": season_lbl, "p1": int(clock.year)})
		_cartouche.custom_minimum_size.x = maxf(160.0, _season.get_minimum_size().x + 28.0 + 6.0 + 28.0 + 12.0)
		if turn != null:
			_refresh_focus()
			_refresh_turn_button()


## Live locale switch handler (design/gdd/localization.md Rule 8, AC-L10N-12, < 50 ms):
## refreshes all mounted HUD, windows, tooltips, open blocking cards, caches, and LlmService
## with 0 WorldDB writes, 0 session.rng draws, and 0 onboarding hint_shown increments.
func _on_locale_changed(new_locale: String) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var backing: String = "en" if new_locale == Loc.PSEUDO_LOCALE else new_locale
	TranslationServer.set_locale(backing)
	WikiData.clear_cache()
	if _llm != null:
		_llm.sync_language(new_locale)
	_sync_hud_chrome_locale()
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		var snap: Dictionary = StateSnapshot.take(session)
		_refresh_boxes(snap)
		_refresh_gp_alerts_locale()
		_refresh_guidance_hud(snap)
		_hint_banner.refresh_locale()
		_toast_stack.refresh_locale()
		_refresh_onboarding_hint(true)
	else:
		_refresh_gp_alerts_locale()
		_alert_row.refresh_locale()
		_hint_banner.refresh_locale()
		_toast_stack.refresh_locale()
	_map.refresh_locale()
	_outliner.refresh_locale()
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		_refresh_outliner()
	_refresh_gp_banner_locale()
	_win.refresh_locale()
	if _win.visible and _win.current_kind() == "news":
		_attach_news_gp_links.call_deferred()
	_places.refresh_locale()
	if _places.visible:
		_rebuild_places()
	_panel.refresh_locale()
	_comparison.refresh_locale()
	_full.refresh_locale()
	_fight.refresh_locale()
	_centre.refresh_locale()
	if _centre.visible and not _centre.showing_event and not _season_gp_events.is_empty():
		_attach_summary_gp_links(_season_gp_events)
	if _way_glimpse_modal != null and _way_glimpse_modal.visible:
		_way_glimpse_modal.refresh_locale()
	_tips.refresh_locale()
	if _menu != null:
		if session != null and not _busy() and not GameQuery.player(session).is_empty():
			var clock: Dictionary = GameQuery.clock(session)
			var season_lbl: String = _loc().fmt.season_name(int(clock.get("season", 0)))
			_menu.seed_text = str(GameQuery.world_seed(session))
			_menu.footer_text = _t("ui.map.world_seed_year", {"p0": _menu.seed_text, "p1": season_lbl, "p2": int(clock.year)})
			var me: Dictionary = GameQuery.player(session)
			_menu.default_name = "%s, %s %d" % [str(me.get("name", "")), season_lbl, int(clock.year)]
		_menu.refresh_locale()
	if new_locale != _last_announced_locale:
		_last_announced_locale = new_locale
		var native_name: String = str(_loc().fmt.current_profile(new_locale).get("native_name", new_locale))
		_announce_polite(_t("a11y.locale_switched", {"locale_name": native_name}))
	_last_locale_switch_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0


## Applies every player setting at once (game-menu.md: a change applies the moment it is made).
func _apply_settings() -> void:
	if _settings == null:
		return
	_audio.apply_settings(_settings)
	if _arg_value("--ui-scale", "") == "":   # a launch argument wins (test runs)
		_ui_scale_pct = int(float(_settings.value("ui_scale")))
		_apply_scale()
	var tips: Dictionary = _cfg.get("tooltips", {}).duplicate(true)
	tips["tooltip_delay"] = float(_settings.value("tooltip_delay"))
	tips["tooltip_lock_delay"] = float(_settings.value("tooltip_lock_delay"))
	tips["tooltip_close_grace"] = float(_settings.value("tooltip_close_grace"))
	var modes: Array = []
	for pair in [["lock_timer", "timer"], ["lock_middle", "middle"], ["lock_click", "click"]]:
		if bool(_settings.value(pair[0])):
			modes.append(pair[1])
	tips["tooltip_lock"] = modes
	_tips.configure(tips)
	var borders: bool = bool(_settings.value("borders"))
	_map.set_borders(borders)
	_borders_button.set_pressed_no_signal(borders)
	_borders_button.accessibility_name = _t("ui.map.borders_on") if borders else _t("ui.map.borders_off")
	if _fight != null and _fight.has_method("set_show_formation_diagram"):
		var show_diagram: bool = not _args.has("--no-formation-diagram") and bool(_settings.value("fight_formation_diagram"))
		_fight.call("set_show_formation_diagram", show_diagram)
	if _arg_value("--shots", "") == "":   # the shot runs set the map's accessibility themselves
		var cb: bool = _args.has("--cb") or str(_settings.value("colourblind")) == "red_green"
		_apply_accessibility(bool(_settings.value("reduced_motion")), cb)
	var sfmt: String = _stone_format()
	if _market_win != null and is_instance_valid(_market_win):
		_market_win.apply_stone_format(sfmt)
	if _barter_win != null and is_instance_valid(_barter_win):
		_barter_win.apply_stone_format(sfmt)
	if _auction_screen != null and is_instance_valid(_auction_screen):
		_auction_screen.apply_stone_format(sfmt)
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		_refresh_boxes(StateSnapshot.take(session))
		_refresh_onboarding_hint()
		if _win.visible and _win.current_kind() in ["market", "inventory", "barter"]:
			_win.refresh()


func _stone_format() -> String:
	if _settings != null:
		return "graded" if str(_settings.value("spirit_stone_format")) == "graded" else "plain"
	return "plain"


func _on_window_setting_changed(key: String, val: Variant) -> void:
	if _settings != null:
		_settings.set_value(key, val)


## Propagates reduced-motion and colourblind mode to MapView, Goods mode/legend, and FightScreen.
func _apply_accessibility(reduced_motion: bool, colourblind: bool) -> void:
	_map.set_accessibility(reduced_motion, colourblind)
	if _fight != null and _fight.has_method("set_colourblind"):
		_fight.call("set_colourblind", colourblind)
	if _fight != null and _fight.has_method("set_reduced_motion"):
		_fight.call("set_reduced_motion", reduced_motion)
	if _beasts_win != null and is_instance_valid(_beasts_win):
		_beasts_win.set("reduced_motion", reduced_motion)
		_beasts_win.set("colourblind", colourblind)
	if _market_win != null and is_instance_valid(_market_win):
		_market_win.reduced_motion = reduced_motion
		_market_win.colourblind = colourblind
	if _barter_win != null and is_instance_valid(_barter_win):
		_barter_win.reduced_motion = reduced_motion
		_barter_win.colourblind = colourblind
	if _auction_screen != null and is_instance_valid(_auction_screen):
		_auction_screen.reduced_motion = reduced_motion
		_auction_screen.colourblind = colourblind
	if _mat_picker != null and is_instance_valid(_mat_picker):
		_mat_picker.set("reduced_motion", reduced_motion)
		_mat_picker.set("colourblind", colourblind)
	if _dao_do_screen != null and is_instance_valid(_dao_do_screen):
		_dao_do_screen.set_accessibility(reduced_motion, colourblind)
	if _toast_stack != null:
		_toast_stack.reduced_motion_override = reduced_motion
	if _active_map_mode == "goods" and session != null:
		_set_province_mode("goods")
	_map.queue_redraw()


## Opens the game menu at [param page]; [param settings_only] in a fight (hud.md Esc rules).
func _open_menu(page: String, opener: Control, settings_only: bool = false) -> void:
	if session == null:
		return
	if _job.is_running() and page != "settings":
		_toast_or_note(_t("err.busy.season_resolving"))
		return
	_tips.close_all()
	_menu.footer_text = ""
	_menu.seed_text = ""
	_menu.read_only_ended = false
	if not _busy():
		var clock: Dictionary = GameQuery.clock(session)
		var season_lbl: String = _loc().fmt.season_name(int(clock.get("season", 0)))
		_menu.seed_text = str(GameQuery.world_seed(session))
		_menu.footer_text = _t("ui.map.world_seed_year", {"p0": _menu.seed_text, "p1": season_lbl, "p2": int(clock.year)})
		var me: Dictionary = GameQuery.player(session)
		_menu.default_name = "%s, %s %d" % [str(me.get("name", "")), season_lbl, int(clock.year)]
		_menu.read_only_ended = _is_ended_playthrough()
	_menu.saves = _save_rows()
	_menu.open_menu(page, opener if opener != null else _end_turn, settings_only)


func _on_menu_visibility() -> void:
	_menu_dim.visible = _menu.visible
	_sync_toast_deferral()
	_audio.play_ui("window_open" if _menu.visible else "window_close")
	_sync_music_context()


func _on_menu_wiki() -> void:
	_menu.close_menu()
	_open_wiki("")


## The saves folder; test runs (--demo, --shot-and-quit, --windowed-run) use "<dir>_test", never real saves.
func _saves_dir() -> String:
	var dir: String = str(_wcfg.get("saves", {}).get("dir", "user://saves"))
	return dir + "_test" if _is_test_run() else dir


## Current data version stamps used to validate save sidecars fail-closed (ADR-0011 §6.3).
func _current_world_versions() -> Dictionary:
	var has_reg: bool = gd != null and gd.registry != null
	return {
		"map_version": str(gd.file(ContinentData.DATA_FILE).get("map_version", "")) if (has_reg and gd.registry.has_file(ContinentData.DATA_FILE)) else "",
		"provinces_version": int(gd.file(Provinces.FILE).get("provinces_version", 0)) if (has_reg and gd.registry.has_file(Provinces.FILE)) else 0,
		"world_data_version": int(gd.file("world_history").get("world_data_version", 0)) if (has_reg and gd.registry.has_file("world_history")) else 0,
	}


static func _file_size_bytes(abs_path: String) -> int:
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return -1
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return -1
	var sz: int = int(f.get_length())
	f.close()
	return sz


## Pure off-thread-safe save-row builder (ADR-0011 §6.3): reads only sidecars (`meta/<slot>.json`),
## applies an explicit typed allowlist (no `row.merge()`), detects stale sidecars via `save_mtime`
## and `save_size`, fails closed when required version stamps are omitted or mismatched, and mirrors
## `GameSession.load_dict()`'s dedicated v2 300-level ladder refusal message.
static func build_save_rows(saves_dir: String, versions: Dictionary) -> Array:
	var rows: Array = []
	var store := SaveStore.new(saves_dir)
	var meta := SaveStore.new(saves_dir.path_join("meta"))
	var map_now: String = str(versions.get("map_version", ""))
	var prov_now: int = int(versions.get("provinces_version", 0))
	var wdv_now: int = int(versions.get("world_data_version", 0))
	var no_details_msg: String = HudReadouts.default_loc().t("ui.map.no_details_for_this_file_an_older_save")
	for slot in store.list_slots():
		var abs_save: String = ProjectSettings.globalize_path(saves_dir.path_join(slot + ".json"))
		if not FileAccess.file_exists(abs_save):
			abs_save = store.describe_path(slot)
		var actual_mtime: int = int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0
		var actual_size: int = _file_size_bytes(abs_save)
		var row := {
			"slot": slot,
			"name": slot,
			"date": "",
			"realm": "",
			"time": "",
			"ok": true,
			"reason": "",
			"unix": actual_mtime,
			"playthrough_mode": "",
			"playthrough_status": "",
		}
		var m: Variant = meta.read(slot)
		if not (m is Dictionary):
			row["reason"] = no_details_msg
			rows.append(row)
			continue
		var md: Dictionary = m as Dictionary
		# Staleness check: if sidecar carries save_mtime/save_size and either mismatches <slot>.json,
		# discard stale sidecar metadata and fall back to sidecar-less notice (deferring to load_dict).
		var has_stat: bool = md.has("save_mtime") or md.has("save_size")
		if has_stat:
			var sm_v: Variant = md.get("save_mtime", null)
			var ss_v: Variant = md.get("save_size", null)
			var stat_ok: bool = DataRegistry.is_json_int(sm_v) and DataRegistry.is_json_int(ss_v) \
				and int(sm_v) == actual_mtime and actual_size >= 0 and int(ss_v) == actual_size
			if not stat_ok:
				row["reason"] = no_details_msg
				rows.append(row)
				continue
		# Explicit typed allowlist (replaces row.merge(m, true)).
		if md.get("name") is String and str(md["name"]).strip_edges() != "":
			row["name"] = str(md["name"])
		if md.get("date") is String:
			row["date"] = str(md["date"])
		if md.get("realm") is String:
			row["realm"] = str(md["realm"])
		# Owned Warning W8: validate raw typed {year, season, realm_index, stage} via typed allowlist
		# so GameMenu Load rows re-render cleanly on live locale switches (falling back to date/realm).
		if DataRegistry.is_json_int(md.get("year", null)) and DataRegistry.is_json_int(md.get("season", null)):
			row["year"] = int(md["year"])
			row["season"] = int(md["season"])
		if DataRegistry.is_json_int(md.get("realm_index", null)) and DataRegistry.is_json_int(md.get("stage", null)):
			row["realm_index"] = int(md["realm_index"])
			row["stage"] = int(md["stage"])
		if md.get("time") is String:
			row["time"] = str(md["time"])
		if DataRegistry.is_json_int(md.get("unix", null)):
			row["unix"] = int(md["unix"])
		var pm: Variant = md.get("playthrough_mode", null)
		if pm is String and (str(pm) == KarmicRules.MODE_ONE_LIFE or str(pm) == KarmicRules.MODE_CONTINUE):
			row["playthrough_mode"] = str(pm)
		var ps: Variant = md.get("playthrough_status", null)
		if ps is String and (str(ps) == KarmicRules.STATUS_ACTIVE or str(ps) == KarmicRules.STATUS_SUCCESSION or str(ps) == KarmicRules.STATUS_ENDED):
			row["playthrough_status"] = str(ps)
		# Fail-closed version gates mirroring GameSession.load_dict() (ADR-0011 §3 & §6.3).
		var ver_v: Variant = md.get("version", null)
		if not DataRegistry.is_json_int(ver_v):
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.made_by_another_version_of_the_game_it_canno")
		elif int(ver_v) == 2:
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.this_save_uses_the_old_300_level_ladder_and")
		elif not GameSession.SAVE_VERSIONS_READ.has(int(ver_v)):
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.made_by_another_version_of_the_game_it_canno")
		elif map_now != "" and (not (md.get("map_version", null) is String) or str(md.get("map_version", "")) != map_now):
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.made_on_another_map_version_it_cannot_be_loa")
		elif prov_now > 0 and (not DataRegistry.is_json_int(md.get("provinces_version", null)) or int(md.get("provinces_version", 0)) != prov_now):
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.made_on_another_provinces_version_it_cannot")
		elif wdv_now > 0 and (not DataRegistry.is_json_int(md.get("world_data_version", null)) or int(md.get("world_data_version", 0)) != wdv_now):
			row["ok"] = false
			row["reason"] = HudReadouts.default_loc().t("ui.map.made_on_another_world_data_version_it_cannot")
		rows.append(row)
	rows.sort_custom(func(a, b): return int(a.get("unix", 0)) > int(b.get("unix", 0)))
	return rows


## The save rows for the menu, newest first: reads sidecars only, never the save payloads.
func _save_rows() -> Array:
	return build_save_rows(_saves_dir(), _current_world_versions())


## Deletes save [param slot] via `SaveStore.delete()` and removes its paired `meta/<slot>.json`
## sidecar (ADR-0011 §6.2, AC-SL-29).
static func delete_save_slot(saves_dir: String, slot: String) -> int:
	var store := SaveStore.new(saves_dir)
	var err: int = store.delete(slot)
	var meta_dir: String = saves_dir.path_join("meta")
	var meta_store := SaveStore.new(meta_dir)
	meta_store.delete(slot)
	# Also remove any raw case/un-normalized sidecar filename if it differs from canonical stem.
	var abs_raw_meta: String = ProjectSettings.globalize_path(meta_dir.path_join(slot + ".json"))
	if FileAccess.file_exists(abs_raw_meta):
		DirAccess.remove_absolute(abs_raw_meta)
	return err


func _on_delete_requested(slot: String) -> void:
	if _busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	var err: int = delete_save_slot(_saves_dir(), slot)
	_menu.saves = _save_rows()
	_menu.set_busy(false, (_t("ui.map.deleted_save", {"p0": slot})) if err == OK else _t("ui.map.could_not_delete_save_error", {"p0": slot, "p1": err}))


## Captures a deep-copied 4-key ADR-0007 `"frontend"` block on the main thread before launching a
## save job (ADR-0007 2026-11-29 amendment, ADR-0011 §§5 & 6.4).
func _snapshot_frontend_block(world_key: String) -> Dictionary:
	var pins_arr: Array = []
	if _pins != null and world_key != "":
		pins_arr = Array(_pins.to_save(world_key).get("outliner_pins", [])).duplicate(true)
	return {
		"outliner_pins": pins_arr,
		"focus_baselines": _focus_baselines.duplicate(true),
		"once_per_bottleneck": _once_per_bottleneck,
		"once_per_lifespan": _once_per_lifespan,
	}


## Validates all 4 ADR-0007 `"frontend"` keys independently with per-field typed guards so missing
## or malformed payloads never crash on the main thread or deadlock `GameMenu`.
static func parse_frontend_block(block: Variant) -> Dictionary:
	var out := {
		"has_pins": false,
		"outliner_pins": [],
		"focus_baselines": {},
		"once_per_bottleneck": false,
		"once_per_lifespan": false,
	}
	if not (block is Dictionary):
		return out
	var d: Dictionary = block as Dictionary
	if d.has("outliner_pins") and d.get("outliner_pins") is Array:
		out["has_pins"] = true
		out["outliner_pins"] = (d.get("outliner_pins") as Array).duplicate(true)
	var raw_fb: Variant = d.get("focus_baselines", null)
	if raw_fb is Dictionary:
		var clean_fb: Dictionary = {}
		for k in (raw_fb as Dictionary):
			var v: Variant = (raw_fb as Dictionary)[k]
			if k is String and (v is String or v is Dictionary or v is int or v is float or v is bool):
				clean_fb[str(k)] = (v as Dictionary).duplicate(true) if v is Dictionary else v
		out["focus_baselines"] = clean_fb
	var raw_bn: Variant = d.get("once_per_bottleneck", null)
	if raw_bn is bool:
		out["once_per_bottleneck"] = bool(raw_bn)
	var raw_ls: Variant = d.get("once_per_lifespan", null)
	if raw_ls is bool:
		out["once_per_lifespan"] = bool(raw_ls)
	return out


func _restore_frontend_block(world_key: String, block: Variant) -> void:
	var parsed: Dictionary = parse_frontend_block(block)
	if bool(parsed.get("has_pins", false)) and _pins != null and world_key != "":
		_pins.from_save(world_key, {"outliner_pins": parsed["outliner_pins"]})
	_focus_baselines = Dictionary(parsed.get("focus_baselines", {})).duplicate(true)
	_once_per_bottleneck = bool(parsed.get("once_per_bottleneck", false))
	_once_per_lifespan = bool(parsed.get("once_per_lifespan", false))


## Clears per-life ADR-0007 Phase C flags on Continue-mode succession or New Game (hud.md:580).
func _clear_frontend_life_flags() -> void:
	_focus_baselines = {}
	_once_per_bottleneck = false
	_once_per_lifespan = false
	_snoozed_alert_ids = {}
	_ignored_alert_seasons = {}
	_hint_shown_keys = {}
	_multi_active = false
	_multi_paused = false
	_multi_stop_latched = false
	_event_preview_override = {}
	_gp_session_alerts.clear()
	_gp_prev_by_place.clear()
	_gp_seen_event_ids.clear()
	_season_gp_events.clear()
	_gp_banner_queue.clear()
	_gp_banner_active = {}
	_gp_banner_elapsed = 0.0
	_gp_banner_hovered = false
	if _gp_banner != null and is_instance_valid(_gp_banner):
		_gp_banner.visible = false


## Picks the next rotating autosave slot in `autosave_1..autosave_<ring_size>`, recycling the oldest
## autosave slot once full and NEVER targeting player-named manual slots (ADR-0011 §6.1, AC-SL-29).
static func next_autosave_slot(saves_dir: String, ring_size: int, last_index: int = 0) -> Dictionary:
	var k: int = maxi(1, ring_size)
	if last_index >= 1 and last_index <= k:
		var next_idx: int = (last_index % k) + 1
		return {"index": next_idx, "slot": "autosave_%d" % next_idx}
	var meta_store := SaveStore.new(saves_dir.path_join("meta"))
	var oldest_idx: int = 1
	var oldest_ts: int = 9223372036854775807
	for idx in range(1, k + 1):
		var candidate: String = "autosave_%d" % idx
		var abs_path: String = ProjectSettings.globalize_path(saves_dir.path_join(candidate + ".json"))
		if not FileAccess.file_exists(abs_path):
			return {"index": idx, "slot": candidate}
		var ts: int = int(FileAccess.get_modified_time(abs_path))
		var m: Variant = meta_store.read(candidate)
		if m is Dictionary and DataRegistry.is_json_int((m as Dictionary).get("unix", null)):
			ts = int((m as Dictionary)["unix"])
		if ts < oldest_ts:
			oldest_ts = ts
			oldest_idx = idx
	return {"index": oldest_idx, "slot": "autosave_%d" % oldest_idx}


## Auto-disambiguates [param raw_name] against [param existing_slots] case-insensitively using
## `_2`, `_3`, ... while trimming the base stem so the final slot stays <= `max_bytes` UTF-8 bytes
## and satisfies `TextNorm.safe_slot_stem()` (ADR-0011 §6.4 Quit & Save contract).
static func disambiguate_slot(raw_name: String, existing_slots: PackedStringArray, max_bytes: int = TextNorm.DEFAULT_SLOT_MAX_BYTES) -> String:
	var cap: int = maxi(TextNorm.MIN_SLOT_MAX_BYTES, max_bytes)
	var base: String = TextNorm.safe_slot_stem(raw_name, cap)
	var taken: Dictionary = {}
	for s in existing_slots:
		taken[str(s).to_lower()] = true
	if not taken.has(base.to_lower()):
		return base
	var n: int = 2
	while true:
		var suffix: String = "_%d" % n
		var base_cap: int = maxi(1, cap - suffix.to_utf8_buffer().size())
		var trimmed: String = base.substr(0, mini(base.length(), base_cap))
		while trimmed.ends_with("_"):
			trimmed = trimmed.substr(0, trimmed.length() - 1)
		if trimmed.is_empty():
			trimmed = TextNorm.DEFAULT_SLOT_STEM
		var candidate: String = TextNorm.safe_slot_stem(trimmed + suffix, cap)
		if not taken.has(candidate.to_lower()):
			return candidate
		n += 1
	return base


func _autosave_interval() -> int:
	return maxi(0, int(_wcfg.get("saves", {}).get("autosave_interval_seasons", 4)))


func _autosave_ring_size() -> int:
	return maxi(1, int(_wcfg.get("saves", {}).get("autosave_slots", 3)))


func _autosave_on_quit_enabled() -> bool:
	return bool(_wcfg.get("saves", {}).get("autosave_on_quit", true))


func _maybe_periodic_autosave() -> void:
	if _is_test_run() or session == null or _busy() or _is_ended_playthrough():
		return
	var interval: int = _autosave_interval()
	if interval <= 0:
		return
	_autosave_seasons_since += 1
	if _autosave_seasons_since >= interval:
		_autosave_seasons_since = 0
		_start_rolling_autosave(false)


func _start_rolling_autosave(quit_after: bool = false) -> bool:
	if session == null or _busy() or _is_ended_playthrough():
		return false
	var pick: Dictionary = next_autosave_slot(_saves_dir(), _autosave_ring_size(), _autosave_last_index)
	_autosave_last_index = int(pick.index)
	var slot: String = str(pick.slot)
	var clock: Dictionary = GameQuery.clock(session)
	var me: Dictionary = GameQuery.player(session)
	var display_name: String = "Autosave %d — %s, %s %d" % [_autosave_last_index, str(me.get("name", "")), str(clock.season_name), int(clock.year)]
	if quit_after:
		_quit_after_save = true
		_quit_mode = "autosave_and_quit"
		if _menu.visible:
			_menu.set_busy(true, _t("ui.map.autosaving"))
	_dispatch_save_job(display_name, slot, true)
	return true


## Captures pre-job main-thread snapshots (ADR-0007 `"frontend"` + sidecar display fields) and
## launches the full off-main-thread save worker job (ADR-0006 D6, ADR-0011 D6.4).
func _dispatch_save_job(display_name: String, slot: String, is_autosave: bool) -> void:
	var clock: Dictionary = GameQuery.clock(session)
	var pt_meta: Dictionary = GameQuery.playthrough_meta(session)
	var snap: Dictionary = StateSnapshot.take(session)
	var realm_label: String = str(GameQuery.player(session).get("realm_label", ""))
	var req := {
		"saves_dir": _saves_dir(),
		"slot": slot,
		"name": display_name,
		"autosave": is_autosave,
		"frontend": _snapshot_frontend_block(_world_key()),
		"versions": _current_world_versions(),
		"sidecar_meta": {
			"name": display_name,
			"date": str(clock.label),
			"realm": realm_label,
			"year": int(clock.get("year", snap.get("year", 0))),
			"season": int(clock.get("season", snap.get("season", 0))),
			"realm_index": int(snap.get("realm_index", 0)),
			"stage": int(snap.get("stage", 0)),
			"playthrough_mode": str(pt_meta.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": str(pt_meta.get("playthrough_status", KarmicRules.STATUS_ACTIVE)),
		},
	}
	_save_target = {"name": display_name, "slot": slot, "autosave": is_autosave}
	_job_kind = "save"
	_job.start(_save_game_job.bind(req))


## Off the main thread (worker job): serializes `session.to_dict(false)` (zero-copy ADR-0011 D4),
## attaches the pre-captured `"frontend"` snapshot to the outer envelope, writes `<slot>.json` via
## `SaveStore.write()`, writes the full sidecar `meta/<slot>.json`, and rebuilds `_save_rows()`.
func _save_game_job(req: Dictionary) -> Dictionary:
	var saves_dir: String = str(req.get("saves_dir", "user://saves"))
	var raw_slot: String = str(req.get("slot", "save"))
	var actual_slot: String = SaveStore.normalize_slot(raw_slot)
	var display_name: String = str(req.get("name", actual_slot))
	var versions: Dictionary = Dictionary(req.get("versions", {}))
	var out: Dictionary = session.to_dict(false)
	if not out.has("db"):
		return {
			"ok": false,
			"err": ERR_INVALID_DATA,
			"meta_err": OK,
			"slot": actual_slot,
			"name": display_name,
			"autosave": bool(req.get("autosave", false)),
			"rows": build_save_rows(saves_dir, versions),
		}
	var frontend_snap: Variant = req.get("frontend", null)
	if frontend_snap is Dictionary:
		out["frontend"] = (frontend_snap as Dictionary).duplicate(true)
	var store := SaveStore.new(saves_dir)
	var err: int = store.write(actual_slot, out)
	var meta_err: int = OK
	if err == OK:
		var abs_save: String = store.describe_path(actual_slot)
		var save_mtime: int = int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0
		var save_size: int = _file_size_bytes(abs_save)
		var sm: Dictionary = Dictionary(req.get("sidecar_meta", {}))
		var sidecar := {
			"name": display_name,
			"date": str(sm.get("date", "")),
			"realm": str(sm.get("realm", "")),
			"year": int(sm.get("year", 0)),
			"season": int(sm.get("season", 0)),
			"realm_index": int(sm.get("realm_index", 0)),
			"stage": int(sm.get("stage", 0)),
			"time": Time.get_datetime_string_from_system(false, true),
			"unix": int(Time.get_unix_time_from_system()),
			"playthrough_mode": str(sm.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": str(sm.get("playthrough_status", KarmicRules.STATUS_ACTIVE)),
			"version": int(out.get("version", 0)),
			"map_version": str(versions.get("map_version", "")),
			"provinces_version": int(versions.get("provinces_version", 0)),
			"world_data_version": int(versions.get("world_data_version", 0)),
			"save_mtime": save_mtime,
			"save_size": save_size,
		}
		var meta_store := SaveStore.new(saves_dir.path_join("meta"))
		meta_err = meta_store.write(actual_slot, sidecar)
	var rows: Array = build_save_rows(saves_dir, versions)
	return {
		"ok": err == OK,
		"err": err,
		"meta_err": meta_err,
		"slot": actual_slot,
		"name": display_name,
		"autosave": bool(req.get("autosave", false)),
		"rows": rows,
	}


func _on_save_requested(name: String, slot: String) -> void:
	if _busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	if _is_ended_playthrough():
		_menu.show_status(_t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
		return
	_menu.set_busy(true, _t("ui.map.saving"))
	_dispatch_save_job(name, slot, false)


func _on_save_done(out: Dictionary) -> void:
	var err: int = int(out.get("err", ERR_INVALID_DATA))
	var meta_err: int = int(out.get("meta_err", OK))
	var slot: String = str(out.get("slot", _save_target.get("slot", "save")))
	var display_name: String = str(out.get("name", _save_target.get("name", slot)))
	var is_autosave: bool = bool(out.get("autosave", _save_target.get("autosave", false)))
	if out.has("rows") and out.get("rows") is Array:
		_menu.saves = Array(out.get("rows", []))
	else:
		_menu.saves = _save_rows()
	var msg: String = ""
	if err == OK:
		_audio.play_ui("save_ok")
		if meta_err != OK:
			msg = _t("ui.map.saved_as_file_json_but_save_details_could_no", {"p0": display_name, "p1": slot})
		else:
			msg = _t("ui.map.saved_as_file_json", {"p0": display_name, "p1": slot})
	else:
		_audio.play_ui("refusal")
		msg = _t("ui.map.the_save_failed_error_is_the_disk_full", {"p0": err})
	_save_target = {}
	if is_autosave and not _menu.visible:
		if err != OK:
			_toast_or_note(_t("ui.map.autosave_failed_error", {"p0": err}))
	else:
		_menu.set_busy(false, msg)
	if _quit_after_save:
		var qm: String = _quit_mode
		_quit_after_save = false
		_quit_mode = ""
		if qm == "autosave_and_quit":
			get_tree().quit()
		elif err == OK:
			get_tree().quit()


## Off-thread `old.shutdown()` teardown (ADR-0006 D6, ADR-0011 §6.4): tracks pending worker handles
## and reaps completed threads periodically in `_process()` and on close/predelete.
func _shutdown_session_async(old: GameSession) -> void:
	if old == null:
		return
	var job := BackgroundCall.new()
	job.start(func() -> bool:
		old.shutdown()
		return true)
	_shutdown_jobs.append(job)


func _reap_shutdown_jobs(wait_all: bool = false) -> void:
	var keep: Array[BackgroundCall] = []
	for j in _shutdown_jobs:
		if j == null:
			continue
		if wait_all:
			if j.is_running():
				j.finish()
		elif j.is_done():
			j.finish()
		elif j.is_running():
			keep.append(j)
	_shutdown_jobs = keep
	if wait_all or (not _busy() and _shutdown_jobs.is_empty()):
		GameQuery.flush_pending_cache_evictions()


## Consumes `newly_earned_achievements` from an ADR-0006 BackgroundCall action or lifecycle return,
## pushing each badge into the bottom-centre [ToastStack] and recording it for the Season Summary
## "This season" echo (hud.md:263, 731, 733, 747; AC-AC-20). Zero main-thread Achievements.check().
func consume_newly_earned_achievements(payload: Dictionary) -> Array[Dictionary]:
	var added: Array[Dictionary] = []
	var raw: Variant = payload.get("newly_earned_achievements", [])
	if not (raw is Array) or (raw as Array).is_empty():
		return added
	var seen_season: Dictionary = {}
	for existing in _season_earned_achievements:
		var eid: String = str(existing.get("id", ""))
		if eid != "":
			seen_season[eid] = true
	for item in (raw as Array):
		if not (item is Dictionary):
			continue
		var badge: Dictionary = (item as Dictionary).duplicate(true)
		var bid: String = str(badge.get("id", ""))
		added.append(badge)
		if _toast_stack != null:
			_toast_stack.push_achievement(badge)
		if bid == "" or not seen_season.has(bid):
			if bid != "":
				seen_season[bid] = true
			_season_earned_achievements.append(badge)
	if not added.is_empty():
		_audio.play_sfx("achievement_unlock")
	return added


## Updates the Presentation-only [AudioManager] music context strictly from UI state and read-only [GameQuery] views.
func _sync_music_context() -> void:
	if _audio == null:
		return
	var in_fight: bool = _fight != null and _fight.visible
	var in_trib: bool = _full != null and _full.visible and _tribulation_screen != null and _tribulation_screen.visible
	var in_special: bool = _full != null and _full.visible and _succession_screen != null and _succession_screen.visible
	var in_menu: bool = _menu != null and _menu.visible and not in_fight and not in_trib
	var at_war: bool = in_fight
	var in_calamity: bool = false
	var sect_key: String = ""
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		var sv: Dictionary = GameQuery.sect(session)
		if not sv.is_empty():
			var cur_sect: Variant = sv.get("sect", null)
			if cur_sect is Dictionary:
				sect_key = str((cur_sect as Dictionary).get("id", ""))
			if bool(sv.get("at_war", false)):
				at_war = true
	_audio.update_music_context({
		"in_menu": in_menu,
		"special_event": in_special,
		"in_tribulation": in_trib,
		"in_calamity": in_calamity,
		"at_war": at_war,
		"sect_key": sect_key,
	})


## Surfaces a subtle localized "Now Playing" toast only when an actual track starts playing in live desktop play.
func _on_music_track_started(track: Dictionary) -> void:
	if _is_test_run() or DisplayServer.get_name() == "headless" or _toast_stack == null:
		return
	var title: String = str(track.get("title", "")).strip_edges()
	if title == "":
		return
	_toast_stack.push_toast({
		"key": "ui.audio.now_playing",
		"params": {"title": title},
	})


## Appends every newly earned achievement from the current season under "This season" in [param lines]
## and drains the pending season echo buffer (preserves all unlocks when > 3 pop simultaneously).
func _append_season_achievement_echo(lines: Array) -> Array:
	var out: Array = lines.duplicate()
	if _season_earned_achievements.is_empty():
		return out
	if not out.is_empty():
		out.append("")
	out.append(_t("ui.map.this_season_achievements_earned"))
	for b in _season_earned_achievements:
		var bname: String = str(b.get("name", b.get("id", "")))
		var bdesc: String = str(b.get("desc", "")).strip_edges()
		out.append("• %s — %s" % [bname, bdesc] if bdesc != "" else "• %s" % bname)
	_season_earned_achievements.clear()
	return out


## Pauses bottom-centre toasts during FightScreen, TribulationScreen, or GameMenu and flushes FIFO on close (hud.md:747).
func _sync_toast_deferral() -> void:
	if _toast_stack == null:
		return
	var in_fight: bool = _fight != null and _fight.visible
	var in_trib: bool = _full != null and _full.visible and _full.current() == _tribulation_screen
	var in_menu: bool = _menu != null and _menu.visible
	_toast_stack.set_deferred_mode(in_fight or in_trib or in_menu)


func _on_load_requested(slot: String) -> void:
	if _busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	_menu.set_busy(true, _t("ui.map.loading"))
	_job_kind = "load"
	_job.start(_load_game.bind(slot))


## Off the main thread (a job): reads save [param slot] into a new session. {ok, lines, session}.
func _load_game(slot: String) -> Dictionary:
	var d: Variant = SaveStore.new(_saves_dir()).read(slot)
	if not (d is Dictionary):
		return {"ok": false, "lines": [_t("ui.map.cannot_read_this_file")]}
	var llm := LlmService.new(gd)
	llm.enabled = false
	llm.sync_language(_loc().active_locale())
	var s := GameSession.new(gd, llm, null, _codex_store, _achievement_store)
	var r: Dictionary = s.load_dict(d, true)
	return {
		"ok": bool(r.get("ok", false)),
		"lines": Array(r.get("lines", [])),
		"newly_earned_achievements": Array(r.get("newly_earned_achievements", [])),
		"session": s if bool(r.get("ok", false)) else null,
		"llm": llm if bool(r.get("ok", false)) else null,
		"frontend": d.get("frontend", null),
	}


func _on_load_done(out: Dictionary) -> void:
	if not bool(out.get("ok", false)) or out.get("session") == null:
		_menu.set_busy(false, " ".join(Array(out.get("lines", [_t("ui.map.the_save_could_not_be_loaded")]))))
		return
	var old: GameSession = session
	session = out.session
	_llm = out.get("llm", null) as LlmService
	if _llm != null:
		_llm.sync_language(_loc().active_locale())
	turn = TurnController.new(session)
	turn.loc = _loc()
	_shutdown_session_async(old)
	_seen_player = ""   # no baseline after a load: no change shows until the next End turn (hud.md Resource box)
	_season_earned_achievements.clear()
	_clear_frontend_life_flags()
	_autosave_seasons_since = 0
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	_restore_frontend_block(_world_key(), out.get("frontend", null))   # ADR-0007 typed per-field restore
	_win.reset_session()
	_panel.close_panel()
	_places.close_panel()
	_full.reset_session()
	_perk_picker.close_picker()
	_way_glimpse_modal.close_modal()
	_toast_stack.clear_all()
	_set_zones_shown(true)
	_menu.set_busy(false, "")
	_menu.close_menu()
	_rebuild_places()
	_refresh()
	consume_newly_earned_achievements(out)
	if _needs_succession():
		_open_full("succession")
		return
	if _is_ended_playthrough():
		var ended_lines: Array = [_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo_2")]
		ended_lines.append_array(Array(out.get("lines", [])))
		ended_lines = _append_season_achievement_echo(ended_lines)
		_centre_summary(_t("ui.map.this_life_has_ended"), ended_lines)
		return
	if str(session.pending_blocker().get("kind", "none")) == "perk_pick":
		if _open_perk_picker_if_pending(true):
			return
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse":
		if _open_way_glimpse_if_pending(true):
			return
	var loaded_lines: Array = _append_season_achievement_echo(Array(out.get("lines", [])))
	_centre_summary(_t("ui.map.game_loaded"), loaded_lines)


func _on_new_game_requested(spec: Dictionary) -> void:
	if _busy():
		_menu.show_status(_t("ui.map.not_while_a_job_is_running"))
		return
	var seed_v: int = int(spec.get("seed", int(Time.get_unix_time_from_system()) % 1000000007))
	_menu.set_busy(true, _t("ui.map.generating_the_world"))
	_job_kind = "start_new_game"
	_job.start(_new_game_with_spec.bind(seed_v, spec))


func _on_start_new_game_done(out: Dictionary) -> void:
	if not bool(out.get("ok", false)) or out.get("session") == null:
		_menu.set_busy(false, _t("ui.map.could_not_start_a_new_game"))
		return
	var old: GameSession = session
	session = out.session
	_llm = out.get("llm", null) as LlmService
	if _llm != null:
		_llm.sync_language(_loc().active_locale())
	turn = TurnController.new(session)
	turn.loc = _loc()
	_shutdown_session_async(old)
	_seen_player = ""
	_season_earned_achievements.clear()
	_clear_frontend_life_flags()
	_autosave_seasons_since = 0
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	_win.reset_session()
	_panel.close_panel()
	_places.close_panel()
	_full.reset_session()
	_perk_picker.close_picker()
	_way_glimpse_modal.close_modal()
	_toast_stack.clear_all()
	_set_zones_shown(true)
	_menu.set_busy(false, "")
	_menu.close_menu()
	_rebuild_places()
	_refresh()
	var ng_res: Dictionary = Dictionary(out.get("result", {}))
	consume_newly_earned_achievements(ng_res)
	if _open_perk_picker_if_pending(false):
		return
	var ng_lines: Array = _append_season_achievement_echo(Array(ng_res.get("lines", [])))
	_centre_summary(_t("ui.map.a_new_life"), ng_lines)


## Inspects `session.pending_blocker()` and pure-peek `GameQuery.succession_view(session)` /
## `GameQuery.character(session, "")`; opens `_perk_picker` when a Birth or Succession Destiny Perk
## offer is waiting (with [param resumed] = true showing the reload-safe resume banner).
func _open_perk_picker_if_pending(resumed: bool = false) -> bool:
	if session == null or _busy():
		return false
	var blk: Dictionary = session.pending_blocker()
	if str(blk.get("kind", "none")) != "perk_pick":
		return false
	var sv: Dictionary = GameQuery.succession_view(session)
	var offer_ids: Array = Array(sv.get("pending_perk_offer", []))
	if offer_ids.is_empty():
		return false
	var cv: Dictionary = GameQuery.character(session, "")
	var cf: Dictionary = Dictionary(cv.get("fate", {}))
	var bm: String = str(cf.get("birth_mode", sv.get("birth_mode", "thien_dinh")))
	var ctx: String = str(blk.get("title", "birth"))
	var pinfo: Dictionary = {
		"name": str(cv.get("name", "")),
		"realm_label": str(cv.get("realm_label", "")),
		"origin": str(cf.get("origin", "")),
		"held_perks": Array(cf.get("perks", [])).duplicate(true),
	}
	var pview: Dictionary = _PerkPickerOverlay.build_offer_view(gd, offer_ids, ctx, bm, resumed, pinfo)
	if Array(pview.get("perks", [])).is_empty():
		return false
	_tips.close_all()
	_centre.hide_window()
	turn.window_open = true
	_perk_picker.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
	_perk_picker.open_picker(pview, _end_turn)
	_process_dim()
	return true


## Dispatches `session.commit_perk(perk_id)` off the main thread via BackgroundCall (ADR-0006, AC-PE-10b).
func _on_perk_confirmed(perk_id: String) -> void:
	if _busy() or session == null:
		return
	_tips.close_all()
	_perk_picker.set_busy(true, _t("ui.map.locking_in_destiny_perk"))
	_job_kind = "commit_perk"
	turn.resolving = true
	_process_dim()
	_job.start(func() -> Dictionary:
		return session.run(session.commit_perk.bind(perk_id)))


## Handles off-thread `commit_perk()` completion: routes achievements, unlocks TurnController, and refreshes HUD.
func _on_commit_perk_done(result: Dictionary) -> void:
	turn.resolving = false
	if not bool(result.get("ok", false)):
		_perk_picker.set_busy(false, "")
		var err_lines: Array = Array(result.get("lines", [_t("ui.map.could_not_apply_destiny_perk")]))
		_perk_picker.show_error(" ".join(err_lines.map(func(x): return str(x))))
		_refresh()
		_process_dim()
		return
	_perk_picker.close_picker()
	turn.window_open = _centre.visible
	_process_dim()
	consume_newly_earned_achievements(result)
	_rebuild_places()
	_refresh()
	_win.refresh()
	_full.refresh()
	var done_lines: Array = _append_season_achievement_echo(Array(result.get("lines", [])))
	_centre_summary(_t("ui.map.destiny_perk_chosen"), done_lines)


## Pure read-only helper: extracts `effect_name -> rule_text` from frozen `gd.file("combat_effects")`.
func _way_effect_rules_map() -> Dictionary:
	var out: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file("combat_effects"):
		return out
	var ef_map: Variant = gd.file("combat_effects").get("effects", {})
	if ef_map is Dictionary:
		for ek in (ef_map as Dictionary):
			var ev: Variant = (ef_map as Dictionary)[ek]
			if ev is Dictionary and str((ev as Dictionary).get("rule", "")) != "":
				out[str(ek)] = str((ev as Dictionary)["rule"])
	return out


## Inspects `session.pending_blocker()` and pure-peek `GameQuery.dao_ways(session)`; opens
## `_way_glimpse_modal` when a Way Glimpse offer (`pending_blocker().kind == "way_glimpse"`) is waiting.
func _open_way_glimpse_if_pending(resumed: bool = false) -> bool:
	if session == null or _busy():
		return false
	var blk: Dictionary = session.pending_blocker()
	if str(blk.get("kind", "none")) != "way_glimpse":
		return false
	var wdata: Dictionary = GameQuery.dao_ways(session)
	var pend: Dictionary = Dictionary(wdata.get("pending_way_glimpse", {}))
	if Array(pend.get("offer_cards", [])).is_empty():
		return false
	var cv: Dictionary = GameQuery.character(session, "")
	var gview: Dictionary = _WayGlimpseModal.build_view(wdata, _way_effect_rules_map(), {
		"name": str(cv.get("name", "")),
		"realm_label": str(cv.get("realm_label", "")),
		"resumed": resumed,
	})
	_tips.close_all()
	_centre.hide_window()
	turn.window_open = true
	_way_glimpse_modal.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
	_way_glimpse_modal.open_modal(gview, _end_turn)
	_process_dim()
	return true


## Dispatches `session.way_pick_glimpse(way_id)` off the main thread via BackgroundCall (`ADR-0006`).
func _on_way_glimpse_chosen(way_id: String) -> void:
	if _busy() or session == null:
		return
	_tips.close_all()
	_way_glimpse_modal.set_busy(true, _t("ui.way.glimpse.committing"))
	_job_kind = "way_pick_glimpse"
	turn.resolving = true
	_process_dim()
	_job.start(func() -> Dictionary:
		return session.run(session.way_pick_glimpse.bind(way_id)))


## Handles off-thread `way_pick_glimpse()` completion: updates HUD, refreshes DaoDoScreen, and shows outcome.
func _on_way_pick_glimpse_done(result: Dictionary) -> void:
	turn.resolving = false
	if not bool(result.get("ok", false)):
		_way_glimpse_modal.set_busy(false, "")
		var err_lines: Array = Array(result.get("lines", [_t("ui.way.glimpse.commit_failed")]))
		_way_glimpse_modal.show_error(" ".join(err_lines.map(func(x): return str(x))))
		_refresh()
		_process_dim()
		return
	_way_glimpse_modal.close_modal()
	turn.window_open = _centre.visible
	_process_dim()
	consume_newly_earned_achievements(result)
	_rebuild_places()
	_refresh()
	_win.refresh()
	_full.refresh()
	var done_lines: Array = _append_season_achievement_echo(Array(result.get("lines", [])))
	var title_k: String = "ui.way.glimpse.declined_title" if bool(result.get("declined", false)) else "ui.way.glimpse.chosen_title"
	_centre_summary(_t(title_k), done_lines)


func _on_quit_requested(save_first: bool) -> void:
	if save_first:
		if _busy():
			_menu.show_status(_t("err.busy.season_resolving"))
			return
		if _is_ended_playthrough():
			_menu.show_status(_t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
			return
		var existing: PackedStringArray = SaveStore.new(_saves_dir()).list_slots()
		var target_slot: String = disambiguate_slot(_menu.default_name, existing)
		_quit_after_save = true
		_quit_mode = "save_and_quit"
		_on_save_requested(_menu.default_name, target_slot)
	else:
		if _autosave_on_quit_enabled() and not _is_test_run() and session != null and not _busy() and not _is_ended_playthrough():
			if _start_rolling_autosave(true):
				return
		get_tree().quit()


## Gamepad Select / View opens the game menu (game-menu.md; Start is held for End turn, hud.md Platform Adaptation).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_pressed():
		var jb_idx: int = (event as InputEventJoypadButton).button_index
		if jb_idx == JOY_BUTTON_BACK:
			if _menu.visible:
				_menu.back_or_close()
			else:
				_open_menu("settings" if _fight.visible else "menu", _menu_button, _fight.visible)
			get_viewport().set_input_as_handled()
		elif jb_idx == JOY_BUTTON_B and _full != null and _full.visible and _full.current() is DaoDoScreen:
			if _busy():
				_dao_do_screen.show_reply([_t("err.busy.season_resolving")])
			elif _tips != null and _tips.is_open():
				_tips.close_top()
			else:
				_full.escape()
			get_viewport().set_input_as_handled()
		elif jb_idx == JOY_BUTTON_Y and (_full == null or not _full.visible) and not _fight.visible and not _menu.visible:
			var focused_ent: Control = _map.focused_map_entity() if _map != null else null
			if focused_ent != null:
				_on_map_tooltip_requested(focused_ent)
				get_viewport().set_input_as_handled()


## Routes key input while FullScreenHost is visible (returns "tooltip", "escape", "menu_save", "menu_load",
## "close_hotkey", or "" when ignored). Esc closes open tooltips before backing out; single-letter close ignores
## Ctrl/Alt shortcuts and active text-input focus.
static func route_full_screen_key(ke: InputEventKey, owner_ctl: Control, tooltip_open: bool, letter_hotkeys: bool,
		current_kind: String, key_kind: String) -> String:
	var fk: Key = ke.physical_keycode
	if fk == KEY_ESCAPE:
		return "tooltip" if tooltip_open else "escape"
	if ke.ctrl_pressed and fk == KEY_S:
		return "menu_save"
	if ke.ctrl_pressed and fk == KEY_L:
		return "menu_load"
	if not ke.ctrl_pressed and not ke.alt_pressed and not InputGuards.is_control_text_input(owner_ctl) \
			and letter_hotkeys and current_kind != "" and key_kind == current_kind:
		return "close_hotkey"
	return ""


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if _menu.visible:
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_menu.back_or_close()
			get_viewport().set_input_as_handled()
		return   # the modal menu owns the keys while it is up
	if _fight.visible:
		return   # the fight screen owns the keys while it is up (its Esc opens the settings-only menu)
	if _full != null and _full.visible:
		# a full screen owns the keys (hud.md: Z1 stays, its boxes tooltip-only); Esc closes open tooltips first,
		# then backs out; the screen's own key closes it again (without Ctrl/Alt or text focus); Ctrl+S / Ctrl+L reach the menu
		var ke := event as InputEventKey
		var fk: Key = ke.physical_keycode
		var owner_full: Control = get_viewport().gui_get_focus_owner()
		var cur_kind: String = _full.current().kind() if _full.current() != null else ""
		if fk == KEY_ESCAPE and _full.current() is _RefiningWindow:
			var rw := _full.current() as _RefiningWindow
			var res_esc: String = rw.handle_escape_with_tooltips(_tips != null and _tips.is_open(), _tips != null and _tips.owns(owner_full))
			if res_esc == "tooltip" and _tips != null:
				_tips.close_top()
			get_viewport().set_input_as_handled()
			return
		if fk == KEY_ESCAPE and _full.current() is _TalismanScreen:
			var ts := _full.current() as _TalismanScreen
			ts.handle_escape(_tips)
			get_viewport().set_input_as_handled()
			return
		if fk == KEY_ESCAPE and _full.current() is DaoDoScreen:
			if _busy():
				_dao_do_screen.show_reply([_t("err.busy.season_resolving")])
				get_viewport().set_input_as_handled()
				return
			if InputGuards.is_text_input_active(get_viewport()):
				InputGuards.cancel_text_input(get_viewport())
				get_viewport().set_input_as_handled()
				return
			if _tips != null and _tips.is_open():
				_tips.close_top()
				get_viewport().set_input_as_handled()
				return
			_full.escape()
			get_viewport().set_input_as_handled()
			return
		var text_active_full: bool = InputGuards.is_text_input_active(get_viewport())
		if text_active_full and fk == KEY_ESCAPE:
			InputGuards.cancel_text_input(get_viewport())
			get_viewport().set_input_as_handled()
			return
		if text_active_full and not ke.ctrl_pressed:
			return
		match route_full_screen_key(ke, owner_full, _tips != null and _tips.is_open(), _letter_hotkeys(), cur_kind, _window_for_key(fk)):
			"tooltip":
				_tips.close_top()
				get_viewport().set_input_as_handled()
			"escape":
				_full.escape()
				get_viewport().set_input_as_handled()
			"menu_save":
				_open_menu("save", _menu_button)
				get_viewport().set_input_as_handled()
			"menu_load":
				_open_menu("load", _menu_button)
				get_viewport().set_input_as_handled()
			"close_hotkey":
				if _full.current() is DaoDoScreen:
					_full.request_back()
				else:
					_close_full()
				get_viewport().set_input_as_handled()
		return
	var key: Key = (event as InputEventKey).physical_keycode
	if (event as InputEventKey).ctrl_pressed and key in [KEY_S, KEY_L]:
		_open_menu("save" if key == KEY_S else "load", _menu_button)
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F1:
		_open_wiki("")
		get_viewport().set_input_as_handled()
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner()
	if (_mat_picker != null and _mat_picker.visible) or (_perk_picker != null and _perk_picker.visible) or (_way_glimpse_modal != null and _way_glimpse_modal.visible) or (_z7_modal_holder != null and _z7_modal_holder.visible):
		if key == KEY_ESCAPE:
			_on_escape(owner_ctl)
			get_viewport().set_input_as_handled()
		return
	var text_active: bool = InputGuards.is_text_input_active(get_viewport())
	if key == KEY_V and _person_open() and not text_active:
		(_win.current() as CharacterWindow).jump_to_verbs()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_ENTER or key == KEY_KP_ENTER:
		if not text_active and (owner_ctl == null or owner_ctl == _end_turn or owner_ctl == _map):
			_try_end_turn()
			get_viewport().set_input_as_handled()
	elif key in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT, KEY_0, KEY_KP_0]:
		if not text_active:   # + and − step about the centre, 0 the fit (hud.md)
			var zstep: float = float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))
			if key == KEY_0 or key == KEY_KP_0:
				_map.zoom_fit()
			else:
				_map.zoom_by(zstep if key == KEY_EQUAL or key == KEY_KP_ADD else 1.0 / zstep)
			get_viewport().set_input_as_handled()
	elif key == KEY_ESCAPE:
		_on_escape(owner_ctl)
		get_viewport().set_input_as_handled()
	elif key == KEY_P and not text_active and _letter_hotkeys():
		_toggle_places(_places_button)
		get_viewport().set_input_as_handled()
	elif not text_active and not (event as InputEventKey).alt_pressed and not (event as InputEventKey).ctrl_pressed and _letter_hotkeys() and _window_for_key(key) != "":
		# window hotkeys from ui_windows.json (hud.md Platform Adaptation: C character, I inventory, ...); a second
		# press closes the window it opened
		var wk: String = _window_for_key(key)
		_toggle_window(wk, _win_buttons.get(wk, _end_turn))
		get_viewport().set_input_as_handled()


func _on_panel_visibility() -> void:
	if _panel.visible:
		_places.close_panel()
		_win.close_panel()
		_tips.close_all()
	_sync_map_blocked_rects()


## Esc does one thing (EscRouter): the focused window first, then the ranked list. The greybox has no banner, confirm
## mode, multi-season run or game menu yet, so those answers do nothing.
func _on_escape(owner_ctl: Control) -> void:
	var focus: String = ""
	if _tips.owns(owner_ctl):
		focus = "tooltip"
	elif owner_ctl != null and (_panel == owner_ctl or _panel.is_ancestor_of(owner_ctl) or _people_list.is_ancestor_of(owner_ctl) or _win.owns(owner_ctl)):
		focus = "panel"
	elif owner_ctl != null and (_places == owner_ctl or _places.is_ancestor_of(owner_ctl)):
		focus = "places"
	elif owner_ctl != null and _centre.is_ancestor_of(owner_ctl):
		focus = "z7"
	var card: bool = _centre.visible and _centre.showing_event
	var mp_open: bool = _mat_picker != null and _mat_picker.visible
	var pp_open: bool = _perk_picker != null and _perk_picker.visible
	var wg_open: bool = _way_glimpse_modal != null and _way_glimpse_modal.visible
	var z7_open: bool = _z7_modal_holder != null and _z7_modal_holder.visible
	var notice_open: bool = _profile_notice_panel != null and is_instance_valid(_profile_notice_panel) and _profile_notice_panel.visible
	var pp_modal_now: bool = pp_open and not _tips.is_open()
	var wg_modal_now: bool = wg_open and not _tips.is_open()
	var text_active: bool = InputGuards.is_text_input_active(get_viewport())
	var is_running_multi: bool = _multi_active or _sealing_strip.visible
	match EscRouter.pick({"modal_open": _comparison.visible or mp_open or pp_modal_now or wg_modal_now or z7_open or notice_open, "focus": focus, "tooltip_open": _tips.is_open(),
			"running": is_running_multi, "text_input_active": text_active,
			"z7_open": _centre.visible, "card_blocking": card, "panel_open": _panel.visible or _people_list.visible or _win.visible, "places_open": _places.visible}):
		"modal":
			if notice_open:
				_dismiss_profile_notice()
			elif z7_open:
				_close_z7_companion_modals()
			elif mp_open:
				_mat_picker.call("handle_escape")
				_process_dim()
			elif wg_modal_now:
				if not _way_glimpse_modal.cancel_inline():
					var wg_opener: Control = owner_ctl if (owner_ctl != null and _way_glimpse_modal.is_ancestor_of(owner_ctl)) else _menu_button
					_open_menu("menu", wg_opener)
			elif pp_modal_now:
				var pp_opener: Control = owner_ctl if (owner_ctl != null and _perk_picker.is_ancestor_of(owner_ctl)) else _menu_button
				_open_menu("menu", pp_opener)
			else:
				_comparison.cancel()
		"stop":
			_latch_multi_stop()
		"text_blur":
			InputGuards.cancel_text_input(get_viewport())
			if owner_ctl != null and is_instance_valid(owner_ctl) and owner_ctl.has_focus():
				owner_ctl.release_focus()
		"tooltip":
			_tips.close_top()
		"panel":
			if _win.visible:
				if not (_win.current() != null and _win.current().has_method("cancel_inline") and _win.current().cancel_inline()):
					_win.close_panel()   # an open chooser or an armed confirm is cancelled first (character-sheet.md)
			else:
				_panel.close_panel()
			_people_list.visible = false
		"places":
			_places.close_panel()
		"z7":
			_centre.hide_window()
			_on_centre_closed()
		"menu":
			_open_menu("menu", _menu_button)
		_:
			pass   # "card" (minimise: not in the greybox)


# --- Tooltip content (design/ux/hud.md, Tooltips: name, key fact, one-line summary, then the Breakdown) -------------

func _tip_stones(_at: Vector2) -> Variant:
	if _busy():
		return ""   # never read the session while a job runs on it
	return {"title": _t("ui.map.spirit_stones_linh_thach"), "fact": _t("ui.map.held") + " " + HudReadouts.format_stones_tooltip(float(StateSnapshot.take(session).linh_thach)),
		"summary": _t("ui.map.the_only_money"), "body": TooltipLayer.parse_body(_t("ui.map.markets_sect_services_and_teleport_arrays_pr")),
		"wiki": "linh_thach"}


func _tip_season(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""   # never read the session while a job runs on it
	return {"title": _season.text, "fact": str(GameQuery.clock(session).label), "summary": _t("ui.map.the_calendar_one_turn_is_one_season"),
		"body": TooltipLayer.parse_body(_t("ui.map.end_the_turn_to_pass_one_mua_season")), "wiki": "mua"}


func _tip_cultivation(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""   # never read the session while a job runs on it
	var snap: Dictionary = StateSnapshot.take(session)
	var rate: Dictionary = GameQuery.breakdown(session, "rate")
	var rate_step: Dictionary = _loc().fmt.format_breakdown_step({"op": "=", "value": float(rate.total), "after": float(rate.total)})
	return {"title": _t("ui.hud.tip.cultivation_title", {"realm": str(snap.realm_label)}), "fact": HudReadouts.cultivation_text(float(snap.tu_vi), GameQuery.level_requirement(session)),
		"summary": _t("ui.hud.tip.cultivation_summary", {"rate": str(rate_step.get("value_text", "0"))}),
		"body": TooltipLayer.parse_body(_t("ui.hud.tip.cultivation_body")),
		"lines": Array(rate.lines), "wiki": "tu_vi"}


func _tip_lifespan(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""   # never read the session while a job runs on it
	var snap: Dictionary = StateSnapshot.take(session)
	var life: Dictionary = GameQuery.breakdown(session, "lifespan")
	var adv_cfg: Dictionary = gd.file("session_advisor") if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor")) else {}
	var life_sev: String = lifespan_severity_for(float(snap.age), float(life.total), adv_cfg)
	var warn: bool = life_sev != "none"
	var warn_mark: String = " (!!)" if life_sev == "urgent" else (" (!)" if life_sev == "warn" else "")
	return {"title": _t("ui.map.lifespan_tho_nguyen"), "fact": HudReadouts.lifespan_text(float(snap.age), float(life.total)) + ((" · " + _t("ui.map.little_lifespan_left") + warn_mark) if warn else ""),
		"summary": _t("ui.map.when_age_reaches_lifespan_this_life_ends"),
		"body": TooltipLayer.parse_body(_t("ui.map.every_mua_season_costs_a_quarter_year_of_tho")),
		"lines": Array(life.lines), "wiki": "tho_nguyen"}


func _tip_power(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""   # never read the session while a job runs on it
	var res: Dictionary = GameQuery.resources(session)
	if int(res.power) < 0:
		return {"title": _t("ui.hud.box.power"), "summary": _t("ui.map.you_have_no_rating_yet_it_comes_from_rated_f")}
	return {"title": _t("ui.hud.box.power"), "fact": ("~" if bool(res.provisional) else "") + HudReadouts.stones_text(float(res.power)),
		"summary": _t("ui.map.your_power_number_provisional_until_your_fir") if bool(res.provisional) else _t("ui.map.your_power_number_from_rated_fights"),
		"body": TooltipLayer.parse_body(_t("ui.map.shown_one_season_late_the_rankings_window_is"))}


func _tip_renown(_at: Vector2) -> Variant:
	return {"title": _t("ui.map.renown_danh_vong"), "summary": _t("ui.map.not_tracked_by_the_game_yet"),
		"body": TooltipLayer.parse_body(_t("ui.map.how_widely_your_deeds_are_known_its_sources"))}


func _tip_sect(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""   # never read the session while a job runs on it
	var res: Dictionary = GameQuery.resources(session)
	return {"title": _t("ui.map.sect_contribution_cong_hien"), "fact": HudReadouts.stones_text(float(res.contribution)),
		"summary": _t("ui.map.earned_by_sect_duties_and_missions_buys_rank")}


## Opens the wiki (design/ux/wiki.md) at [param key] ("" the index; a bare term id from a tooltip is a term entry).
## The tooltip chain closes first; an open wiki takes the entry as a new history step.
func _open_wiki(key: String) -> void:
	_tips.close_all()
	if _full.visible:
		_close_full()
	_open_window("wiki", key, "", _end_turn)


## The player's place id (GameQuery; the screen reads no session member itself, ADR-0006 decision 4).
func _here_id() -> String:
	return str(GameQuery.player(session).get("location_id", ""))


## The value of launch argument [param name], given as "--name value" or "--name=value"; [param fallback] when absent.
func _arg_value(name: String, fallback: String) -> String:
	for a in _args:
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	var i: int = _args.find(name)
	return _args[i + 1] if i != -1 and i + 1 < _args.size() else fallback


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_right_rail.call_deferred()
		_layout_bottom_toolbar.call_deferred()
	elif what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _job.is_running():
			var finished_out: Variant = _job.finish()
			if finished_out is Dictionary:
				var stray: Variant = (finished_out as Dictionary).get("session", null)
				if stray is GameSession and stray != session:
					(stray as GameSession).shutdown()
		_reap_shutdown_jobs(true)
		if session != null:
			session.shutdown()
		if what == NOTIFICATION_PREDELETE:
			_free_unparented_member_nodes()


func _free_unparented_member_nodes() -> void:
	if _dao_do_screen != null and is_instance_valid(_dao_do_screen):
		for dnode in [_dao_do_screen._minimap, _dao_do_screen._canvas, _dao_do_screen._card, _dao_do_screen._card_box, _dao_do_screen._side_tree_view, _dao_do_screen._way_graph_view, _dao_do_screen._mastery_badge, _dao_do_screen._mastery_popover, _dao_do_screen._mastery_scroll, _dao_do_screen._mastery_box]:
			if dnode != null and is_instance_valid(dnode) and (dnode as Node).get_parent() == null:
				(dnode as Node).free()
	for n in [
		_map, _loading, _loading_label, _z1, _z1_boxes, _strip, _cartouche, _season_icon,
		_alert_row, _hint_banner, _gp_banner, _gp_banner_glyph, _gp_banner_label, _gp_banner_jump, _gp_banner_close,
		_reminder_pip, _reminder_pip_lbl, _z3, _z4, _z5, _mode_legend,
		_toast_stack, _stones, _box_life, _box_cult, _box_power, _box_renown, _box_sect, _season,
		_focus, _zoom_button, _comparison, _end_turn, _turn_note, _sheet_button, _portrait, _panel,
		_province, _fight, _people_list, _places, _win, _menu, _audio, _full, _dao_do_screen, _tribulation_screen,
		_succession_screen, _refining_screen, _talisman_screen, _sealing_strip, _sealing_label,
		_sealing_bar, _sealing_stop_btn, _sealing_step_btn, _sealing_inspect_btn, _sealing_cancel_btn,
		_multi_strip, _multi_label, _multi_bar, _multi_stop_btn, _multi_step_btn, _multi_end_btn,
		_mat_picker, _perk_picker, _way_glimpse_modal, _menu_dim, _borders_button, _names_button, _outliner, _tips, _centre, _dim,
	]:
		if n != null and is_instance_valid(n) and (n as Node).get_parent() == null:
			(n as Node).free()


# --- Demo run for screenshots ----------------------------------------------------------------------------------------

func _run_demo() -> void:
	var dir: String = _arg_value("--shot-dir", "user://hud-greybox")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var tag: String = "%dx%d" % [get_viewport_rect().size.x, get_viewport_rect().size.y]
	if get_window().content_scale_factor != 1.0:   # a scaled run is named by its window and scale, not its layout size
		tag = "%dx%d-scale%d" % [get_window().size.x, get_window().size.y, roundi(get_window().content_scale_factor * 100.0)]
	await _shot(dir, "00-loading", tag)
	while session == null:
		await get_tree().process_frame
	await _frames(10)
	await _shot(dir, "01-new-life-summary", tag)
	await _demo_close_centre()
	await _shot(dir, "02-map", tag)
	_open_sheet()
	await _frames(5)
	await _shot(dir, "03-character-panel", tag)
	_win.close_panel()
	var n: int = 0
	for i in 3:
		await _demo_answer_events(dir, tag)
		await _demo_wait_cooldown()
		_try_end_turn()
		await _frames(2)
		if i == 0:
			await _shot(dir, "06-resolving", tag)
		await _wait_job()
		await _frames(5)
		await _shot(dir, "07-season-summary-%d" % i, tag)
		await _demo_close_centre()
		n += 1
	await _demo_answer_events(dir, tag)
	var target: String = _nearest_known_place()
	if target != "":
		_on_place_clicked(target)
		await _frames(5)
		await _shot(dir, "08-comparison-travel", tag)
		_comparison.confirm()
		await _frames(5)
		await _shot(dir, "08b-travel-focus", tag)
		await _demo_wait_cooldown()
		_try_end_turn()
		await _wait_job()
		await _frames(5)
		await _shot(dir, "09-journey-summary", tag)
		await _demo_close_centre()
		await _demo_answer_events(dir, tag)
		await _shot(dir, "10-after-journey", tag)
	await _demo_real_input(dir, tag)
	get_tree().quit()


## Drives the screen through real input events (keys and mouse clicks through the viewport, not handler calls) and
## prints one "INPUT CHECK" line per check, so a run proves input works, not only that the screen renders.
func _demo_real_input(dir: String, tag: String) -> void:
	await _demo_answer_events(dir, tag)
	await _key(KEY_C)
	_check("C opens the character panel", _win.visible and _win.current_kind() == "character")
	await _shot(dir, "11-input-sheet-by-key", tag)
	await _key(KEY_ESCAPE)
	_check("Esc closes the panel", not _win.visible)
	await _click(_portrait.get_global_rect().get_center())
	_check("clicking the portrait opens the character panel", _win.visible and _win.current_kind() == "character")
	await _shot(dir, "11b-input-sheet-by-portrait", tag)
	await _key(KEY_ESCAPE)
	var target: String = _clickable_known_place()
	if target != "":
		var rec: Dictionary = GameQuery.place(session, target)
		var at: Vector2 = _map.global_position + _map.tile_to_local(Vector2i(int(rec.tile[0]), int(rec.tile[1])))
		await _click(at)
		_check("clicking a place opens the focus comparison with Travel preselected", _comparison.visible and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + target)
		await _shot(dir, "12-input-place-clicked", tag)
		var confirm_btn: Button = null
		for b in _comparison.find_children("*", "Button", true, false):
			if b.text == _t("ui.dao_do.confirm"):
				confirm_btn = b
		if confirm_btn != null:
			await _click(confirm_btn.get_global_rect().get_center())
		_check("confirming in the comparison sets Travel to it", turn.focus == TurnController.FOCUS_TRAVEL and turn.destination_id == target and not _comparison.visible)
	await _demo_wait_cooldown()
	var year_before: int = int(GameQuery.clock(session).index)
	await _click(_end_turn.get_global_rect().get_center())
	await _wait_job()
	await _frames(5)
	_check("clicking End turn passes a season", int(GameQuery.clock(session).index) != year_before)
	_check("the summary opens after the turn", _centre.visible)
	await _shot(dir, "13-input-summary-by-click", tag)
	await _key(KEY_ENTER)
	_check("Enter on the summary closes it", not _centre.visible or session.has_pending_event())
	await _demo_answer_events_by_click(dir, tag)
	await _demo_wait_cooldown()
	_end_turn.grab_focus()
	await _frames(2)
	var before2: int = int(GameQuery.clock(session).index)
	await _key(KEY_ENTER)
	await _wait_job()
	await _frames(5)
	_check("Enter on a focused End turn passes a season", int(GameQuery.clock(session).index) != before2)
	await _shot(dir, "14-input-enter-end-turn", tag)
	await _key(KEY_ENTER)
	await _demo_answer_events_by_click(dir, tag)
	await _demo_bubbles(dir, tag)
	await _demo_places(dir, tag)
	await _demo_tooltips(dir, tag)
	await _demo_person_and_fight(dir, tag)


## The tooltip layer through real input: hover, a nested word, a middle-click lock, a consumed click outside; then the
## keyboard: Q, Enter on a word, Tab wrapping, Esc one level at a time with focus going back; then the 5th level's
## word opening the wiki.
func _demo_tooltips(dir: String, tag: String) -> void:
	_tips.close_all()
	await _frames(10)
	await _move(_stones.get_global_rect().get_center())
	await _seconds(0.6)   # the delay is in seconds (0.3 s); frames run faster than 60 a second here
	_check("hovering the spirit stones opens their tooltip (opened: %s; hovered: %s)" % [str(_tips.chain.levels[0].content.get("title", "")) if _tips.is_open() else "none", str(get_viewport().gui_get_hovered_control().get_path()) if get_viewport().gui_get_hovered_control() != null else "none"],
		_tips.is_open() and str(_tips.chain.levels[0].content.get("title", "")).contains("Spirit stones"))
	var ws: Array = _tips.words(0)
	if not ws.is_empty():
		await _move((ws[0] as Control).get_global_rect().get_center())
		await _seconds(0.6)   # the delay is in seconds (0.3 s); frames run faster than 60 a second here
		_check("hovering a highlighted word opens a second tooltip (levels %d; %s)" % [_tips.chain.levels.size(), _demo_under((ws[0] as Control).get_global_rect().get_center())],
			_tips.chain.levels.size() == 2)
		if _tips.view(1) != null:
			await _move(_tips.view(1).get_global_rect().get_center())
			await _frames(3)
			await _mouse_button(_tips.view(1).get_global_rect().get_center(), MOUSE_BUTTON_MIDDLE)
			_check("a middle click locks the chain", _tips.chain.is_locked())
			await _shot(dir, "22-tooltip-nested", tag)
			var away: Vector2 = _map.get_global_rect().get_center() + Vector2(0, 120)
			await _move(away)
			await _seconds(1.0)   # longer than the 0.3 s grace
			_check("a locked chain stays open with the pointer away", _tips.chain.levels.size() == 2)
			await _click(away)
			_check("a click outside closes it and does not reach the map", not _tips.is_open() and not _comparison.visible and not _panel.visible)
	# Keyboard
	_stones.grab_focus()
	await _frames(2)
	await _key(KEY_Q)
	_check("Q opens the focused readout's tooltip, locked, with focus inside", _tips.chain.is_locked() and _tips.owns(get_viewport().gui_get_focus_owner()))
	await _key(KEY_ENTER)
	_check("Enter on a highlighted word opens its tooltip with focus in it", _tips.chain.levels.size() == 2 and _tips.owns(get_viewport().gui_get_focus_owner()))
	for i in 6:
		await _key(KEY_TAB)
	_check("Tab wraps inside the tooltip", _tips.view(1) != null and _tips.view(1).is_ancestor_of(get_viewport().gui_get_focus_owner()))
	var back_to: Control = _tips.words(0)[0] if not _tips.words(0).is_empty() else null
	await _key(KEY_ESCAPE)
	_check("Esc closes only the top tooltip and focus goes back to its word", _tips.chain.levels.size() == 1 and get_viewport().gui_get_focus_owner() == back_to)
	await _key(KEY_ESCAPE)
	_check("Esc again closes the root and focus goes back to the source", not _tips.is_open() and get_viewport().gui_get_focus_owner() == _stones)
	# Depth: Enter down the first words to the 5th level, whose word opens the wiki.
	await _key(KEY_Q)
	for lvl in 4:
		await _key(KEY_ENTER)
	_check("five levels open", _tips.chain.levels.size() == 5)
	await _shot(dir, "23-tooltip-depth-5", tag)
	await _key(KEY_ENTER)
	_check("a word at the 5th level opens the wiki instead of a 6th level", _win.visible and _win.current_kind() == "wiki" and not _tips.is_open())
	await _shot(dir, "24-wiki-stub", tag)
	await _key(KEY_ESCAPE)
	_check("Esc closes the wiki panel", not _win.visible)
	await _demo_answer_events(dir, tag)
	await _demo_wait_cooldown()
	_end_turn.grab_focus()
	_try_end_turn()
	await _wait_job()
	await _frames(5)
	await _key(KEY_ESCAPE)
	_check("Esc closes the season summary (a waiting event's card shows instead)", not _centre.visible or _centre.showing_event)
	await _demo_close_centre()
	await _demo_answer_events(dir, tag)


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout


## The person window and the fight screen through real input: open a person, V to the verbs, Greet, then a practice
## fight played at 4×, skipped to the end and closed with Esc.
func _demo_person_and_fight(dir: String, tag: String) -> void:
	_tips.close_all()
	var here: String = _here_id()
	var people: Array = GameQuery.people_at(session, here)
	var at_home: bool = not people.is_empty()
	if not at_home:   # the Travel step lands where its row sits on screen, so at some sizes the place is empty
		for pl in GameQuery.known_places(session):
			people = GameQuery.people_at(session, str(pl.id))
			if not people.is_empty():
				break
	var pick: String = ""
	var my_realm: int = int(StateSnapshot.take(session).get("realm_index", 0))
	var best: int = -1
	for x in people.slice(0, 20):   # the opponent whose practice fight shows the most stacks, statuses and steps
		var f: Dictionary = GameQuery.practice_fight(session, str(x.id))
		var score: int = Array(f.get("rows", [])).filter(func(r): return str(r.kind) in ["stacks", "status", "step", "feed", "effect"]).size()
		if score > best or (score == best and int(x.realm_index) == my_realm):
			best = score
			pick = str(x.id)
	_check("there is someone to open", pick != "")
	if pick == "":
		return
	# Through the map: the people bubble at your place counts everyone there, met or not, and opens them.
	_refresh()
	await _frames(3)
	var bubble: Control = null
	for c in _map.find_children("*", "MapBubble", true, false):
		if str(c.kind) == "people" and (c as Control).is_visible_in_tree() and at_home:
			bubble = c
	if at_home:
		_check("your place shows a people bubble in a new game", bubble != null)
	else:
		print("INPUT CHECK SKIP: nobody at your place after the Travel step at this size; the person opens directly")
	if bubble != null:
		await _click(bubble.get_global_rect().get_center())
		await _frames(5)
		if not _person_open() and _panel.visible and _panel.mode() == "people":
			var link := _panel.find_child("NameLink_" + pick, true, false) as Control
			if link != null and link.is_visible_in_tree():
				await _click(link.get_global_rect().get_center())
			await _frames(5)
	if not _person_open():
		_open_person(pick, _end_turn)
		await _frames(5)
	_check("the person window opens with the person's sheet", _person_open() and _person_shown() != "")
	await _shot(dir, "25-person-window", tag)
	await _key(KEY_V)
	await _frames(3)
	await _shot(dir, "26-person-verbs", tag)
	var greet: Button = null
	for b in _win.find_children("*", "Button", true, false):
		if str(b.text).contains("Greet") and not (b as Button).disabled:
			greet = b
	if greet != null:
		await _click(greet.get_global_rect().get_center())
		await _wait_job()
		await _frames(5)
		_check("Greet runs and its reply shows in the reply strip", _person_open() and _win.current().reply_text() != "")
		await _shot(dir, "27-person-greet", tag)
	var fight_btn: Button = null
	for b in _win.find_children("*", "Button", true, false):
		if str(b.text) == _t("ui.map.practice_fight"):
			fight_btn = b
	_check("the window offers a practice fight", fight_btn != null)
	if fight_btn == null:
		return
	await _click(fight_btn.get_global_rect().get_center())
	await _frames(5)
	_check("the practice fight opens the fight screen", _fight.visible)
	_check("each side shows its arts as painted slots", _fight.art_slots("A").size() > 0 and _fight.art_slots("B").size() > 0
		and _fight.art_slots("A").all(func(sl): return sl.icon != null))
	await _shot(dir, "28-fight-start", tag)
	await _key(KEY_3)
	await _key(KEY_SPACE)
	await _seconds(0.8)
	await _shot(dir, "29-fight-playing", tag)
	_check("art slots charge and fire during playback", _fight.art_slots("A").any(func(sl): return sl.charge < 1.0 or sl.flash > 0.0))
	await _key(KEY_S)
	await _frames(3)
	_check("S skips to the end and the ending is labelled", _fight.ended())
	await _shot(dir, "30-fight-end", tag)
	await _demo_fight_log(dir, tag)
	await _key(KEY_ESCAPE)
	await _frames(3)
	_check("Esc closes the fight screen once it has ended", not _fight.visible)
	await _key(KEY_ESCAPE)
	_check("Esc closes the person window", not _person_open())


## The fight log through real input, on an ended fight: the result line comes first; a folded line opens on a click;
## Up / Down move the selection; the foe filter hides the foe's lines; Full shows one line per pulse.
func _demo_fight_log(dir: String, tag: String) -> void:
	if not _fight.visible or not _fight.ended():
		_check("the fight log checks need an ended fight on screen", false)
		return
	var view: FightLogView = _fight.log_view()
	var table: Dictionary = _cfg.get("fight_screen", {}).get("effect_icons", {})
	var chips: Array = _fight.chips("A", "status") + _fight.chips("B", "status")
	_check("the fight screen has its ui_hud.json settings (it was configured before they loaded)", _fight.log_button("summary") != null
		and table.size() > 1 and chips.all(func(c): return c.icon != null or not table.has(str(c.short))))
	var ids: PackedStringArray = view.line_ids()
	_check("the ended fight's log starts with the result and its reasons", ids.size() > 1 and ids[0] == "result"
		and view.line_text(0).contains(";"))
	var folded: int = -1
	for i in ids.size():
		if ids[i].begins_with("s:") and view.line_text(i).contains("×"):
			folded = i
			break
	_check("repeats fold into one line with a count", folded >= 0)
	if folded >= 0:
		var before: int = ids.size()
		await _click(view.get_child(0).get_child(folded).get_global_rect().get_center())
		await _frames(3)
		_check("clicking a folded line opens its repeats", view.line_ids().size() > before and view.selected_id() == ids[folded])
		await _shot(dir, "31-fight-log-open", tag)
	view.grab_focus()
	var sel: String = view.selected_id()
	await _key(KEY_DOWN)
	await _frames(2)
	_check("Down moves the log's selection", view.selected_id() != sel and view.selected_id() != "")
	await _click(_fight.log_button("B").get_global_rect().get_center())
	await _frames(3)
	var foe_lines: int = Array(view.line_ids()).filter(func(id): return _fight.log_line_side(str(id)) == "B").size()
	_check("the Foe filter hides the foe's lines", not _fight.log_button("B").button_pressed and foe_lines == 0)
	await _shot(dir, "32-fight-log-you-only", tag)
	await _click(_fight.log_button("B").get_global_rect().get_center())
	await _click(_fight.log_button("full").get_global_rect().get_center())
	await _frames(3)
	var full_ids: PackedStringArray = view.line_ids()
	_check("Full shows one line per pulse with health and linh lực after", full_ids.size() > 1 and full_ids[1].begins_with("f:")
		and view.line_text(1).contains(_t("ui.fight.linh_luc")))
	await _shot(dir, "33-fight-log-full", tag)
	await _click(_fight.log_button("summary").get_global_rect().get_center())
	await _frames(2)


## Moves the pointer to [param at] (layout coordinates). Since Godot 4.3 hover follows the real cursor, not pushed
## motion events, so the demo warps the cursor itself (measured 2026-11-22) and also sends the motion event.
func _move(at: Vector2) -> void:
	Input.warp_mouse(at * get_window().content_scale_factor)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)   # layout coordinates (the UI scale stretches the window)
	await _frames(2)


func _mouse_button(at: Vector2, button: MouseButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = at
		ev.global_position = at
		ev.button_index = button
		ev.pressed = pressed
		get_viewport().push_input(ev, true)
		await _frames(2)


## The Places panel through real input: P, route times filling in, a row selected, Enter for details, Esc, and
## "Travel here" into the comparison.
func _demo_places(dir: String, tag: String) -> void:
	_end_turn.grab_focus()
	await _frames(2)
	await _key(KEY_P)
	_check("P opens the Places panel", _places.visible)
	var guard: int = 0
	while not _places.pending_ids().is_empty() and guard < 600:
		await get_tree().process_frame
		guard += 1
	_check("every route time is worked out", _places.pending_ids().is_empty())
	var plist: ItemList = _places.find_children("*", "ItemList", true, false)[0]
	var row_i: int = -1
	for i in plist.item_count:
		if plist.is_item_selectable(i):
			row_i = i
			break
	if row_i >= 0:
		await _move(plist.get_global_transform() * plist.get_item_rect(row_i).get_center())
		await _seconds(0.6)
		_check("hovering a Places row shows the whole row (opened: %s; %s)" % [str(_tips.chain.levels[0].content.get("title", "")) if _tips.is_open() else "none", _demo_under(plist.get_global_transform() * plist.get_item_rect(row_i).get_center())],
			_tips.is_open() and str(_tips.chain.levels[0].content.get("title", "")) == plist.get_item_text(row_i))
		await _move(_map.get_global_rect().get_center() + Vector2(0, 160))
		await _seconds(0.6)
		plist.select(row_i)
		plist.grab_focus()
		await _frames(2)
		await _key(KEY_Q)
		_check("Q on the list opens the selected row's tooltip", _tips.chain.is_locked() and str(_tips.chain.levels[0].content.get("title", "")) == plist.get_item_text(row_i))
		await _key(KEY_ESCAPE)
		_check("Esc closes that tooltip and focus goes back to the list", not _tips.is_open() and get_viewport().gui_get_focus_owner() == plist)
	var target: String = _nearest_known_place()
	if target != "":
		_places.select_place(target)
		await _wait_map()   # the glide runs on real time: wait until the map is at rest
		_check("selecting a row centres the map at region zoom (%.1f px per tile)" % _map.tile_scale(), _map.is_region_zoom() and _map.tile_scale() >= 11.9)
		await _shot(dir, "20-places-panel", tag)
		var travel_btn: Button = null
		for b in _places.find_children("*", "Button", true, false):
			if b.text == _t("ui.map.travel_here"):
				travel_btn = b
		if travel_btn != null:
			await _click(travel_btn.get_global_rect().get_center())
			_check("Travel here opens the comparison with Travel preselected", _comparison.visible and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + target)
			# Travel with the panel open: after the season it must describe the new place, not the old one.
			_comparison.confirm()
			await _demo_wait_cooldown()
			_try_end_turn()
			await _wait_job()
			await _frames(3)
			var now_at: String = str(GameQuery.here(session).get("name", ""))
			_check("after travelling with Places open it shows the new place (%s)" % now_at, _places.visible and _places.here_name() == now_at)
			await _demo_close_centre()
			await _demo_answer_events(dir, tag)
			if not _places.visible:
				await _key(KEY_P)
	if _places.visible:
		var list: ItemList = _places.find_children("*", "ItemList", true, false)[0]
		var row: String = _nearest_known_place()
		if row != "":
			_places.select_place(row)   # the rebuild after the journey leaves no row selected
		list.grab_focus()
		await _frames(2)
		await _key(KEY_ENTER)
		_check("Enter on a row opens the place's details", _panel.visible and not _places.visible)
		await _shot(dir, "21-place-details", tag)
		await _key(KEY_ESCAPE)
	await _key(KEY_P)
	await _key(KEY_P)
	await _key(KEY_ESCAPE)
	_check("Esc closes the Places panel", not _places.visible)
	# with nothing left to close, Esc opens the game menu (design/ux/game-menu.md); Esc again closes it
	if _menu.visible:
		_check("Esc with nothing open opens the game menu", true)
		await _key(KEY_ESCAPE)
		await _frames(2)
		_check("Esc closes the game menu and its dim", not _menu.visible and not _menu_dim.visible)


## Region zoom and the map bubbles through real input (keys and clicks).
func _demo_bubbles(dir: String, tag: String) -> void:
	_end_turn.grab_focus()
	await _frames(2)
	var area_before: int = _map.visible_bubbles().filter(func(b): return b.kind != "player" and b.kind != "abode").size()
	_check("continent zoom shows no area bubbles", area_before == 0)
	var z0: float = _map.tile_scale()
	await _key(KEY_EQUAL)
	await _wait_map()
	_check("+ zooms in one step (%.2f -> %.2f px per tile)" % [z0, _map.tile_scale()], _map.tile_scale() > z0 * 1.2 and not _map.is_region_zoom())
	for i in 8:   # step in until the relief leads (Map zoom: the transition band)
		if _map.is_region_zoom():
			break
		await _key(KEY_EQUAL)
		await _wait_map()
	_check("stepping in crosses the band to region zoom (%.2f px per tile, relief %.2f)" % [_map.tile_scale(), _map.near_weight()], _map.is_region_zoom() and _map.drawn_layer() == "near")
	_toggle_zoom()   # back to the fit, then Region view: a glide to region zoom around the player (+ and - zoom about the centre)
	await _wait_map()
	_toggle_zoom()
	await _wait_map()
	_check("Region view glides to region zoom around you (%.1f px per tile)" % _map.tile_scale(), _map.is_region_zoom() and _map.tile_scale() >= 11.9)
	await _frames(5)
	await _shot(dir, "16-region-bubbles", tag)

	var shown: Array = _map.visible_bubbles()
	var area: Array = shown.filter(func(b): return b.kind != "player" and b.kind != "abode")
	_check("region zoom shows area bubbles (%d)" % area.size(), area.size() > 0)
	_check("no more than bubbles_max area bubbles", area.size() <= int(_bubble_cfg().get("max", 12)))
	var here: String = _here_id()
	var away: Array = area.filter(func(b): return b.place_id != here)
	if not away.is_empty():
		await _click((away[0] as Control).get_global_rect().get_center())
		_check("a bubble at another place opens the comparison with Travel preselected", _comparison.visible and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + str(away[0].place_id))
		await _shot(dir, "17-bubble-elsewhere-comparison", tag)
		await _key(KEY_ESCAPE)
		_check("Esc closes the comparison without changing the focus", not _comparison.visible)
	# bubbles are rebuilt on every refresh: look them up again after each action
	var mine: Array = _map.visible_bubbles().filter(func(b): return b.kind != "player" and b.kind != "abode" and b.place_id == here)
	if not mine.is_empty():
		var mine_kind: String = mine[0].kind
		(mine[0] as Control).grab_focus()
		await _frames(2)
		await _key(KEY_ENTER)
		_check("Enter on a focused bubble here acts like a click (%s)" % mine_kind, _panel.visible or _comparison.visible or _win.visible or _full.visible)
		await _shot(dir, "18-bubble-here", tag)
		await _key(KEY_ESCAPE)
	var me: Array = _map.visible_bubbles().filter(func(b): return b.kind == "player")
	if not me.is_empty():
		var at_me: Vector2 = (me[0] as Control).get_global_rect().get_center()
		await _click(at_me)
		_check("clicking your bubble opens the character sheet (window %s; %s)" % [_win.current_kind() if _win.visible else "closed", _demo_under(at_me)],
			_win.visible and _win.current_kind() == "character")
		await _key(KEY_ESCAPE)
	_end_turn.grab_focus()
	await _frames(2)
	var zr: float = _map.tile_scale()
	await _key(KEY_MINUS)
	await _wait_map()
	_check("- zooms out one step", _map.tile_scale() < zr * 0.85)
	await _key(KEY_0)
	await _wait_map()
	_check("0 returns to the fit: continent zoom with the political map", not _map.is_region_zoom() and _map.drawn_layer() == "far" and _map.politics_probe(1).bold > 0)
	await _frames(5)
	await _shot(dir, "19-back-to-continent", tag)


## Waits until the map's zoom and pan are at rest (at most 3 s): the motion runs on real time, frames on the machine.
func _wait_map() -> void:
	var t0: int = Time.get_ticks_msec()
	await _frames(2)
	while _map.is_moving() and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	await _frames(2)


## Answers waiting events by clicking the first enabled option button on the card.
func _demo_answer_events_by_click(dir: String, tag: String) -> void:
	var k: int = 0
	while session.has_pending_event() and k < 4:
		if not _centre.visible:
			_show_event()
			await _frames(5)
		var button: Button = null
		for b in _centre.find_children("*", "Button", true, false):
			if b.visible and not b.disabled:
				button = b
				break
		if button == null:
			return
		await _click(button.get_global_rect().get_center())
		await _wait_job()
		await _frames(5)
		_check("clicking an event option answers it", _centre.visible)
		await _shot(dir, "15-input-outcome-%d" % k, tag)
		await _key(KEY_ENTER)
		k += 1


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(2)
	await _frames(3)


func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)
	await _frames(2)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = at
		ev.global_position = at
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		get_viewport().push_input(ev, true)
		await _frames(2)
	await _frames(3)


## What the demo's pointer is over, for a failed check's message: the hovered control and the point.
func _demo_under(at: Vector2) -> String:
	var h: Control = get_viewport().gui_get_hovered_control()
	return "hovered: %s %s at %s, real cursor at %s" % [str(h.get_path()) if h != null else "none", str(h.get("kind")) if h != null and h.get("kind") != null else "", str(at), str(get_global_mouse_position())]


func _check(what: String, ok: bool) -> void:
	print("INPUT CHECK %s: %s" % ["PASS" if ok else "FAIL", what])


## Answers every waiting event with its first allowed option, saving the card and the outcome.
func _demo_answer_events(dir: String, tag: String) -> void:
	var k: int = 0
	while session.has_pending_event() and k < 4:
		_show_event()
		await _frames(5)
		await _shot(dir, "04-event-card-%d-%d" % [_shots, k], tag)
		var pick: int = -1
		for i in Array(GameQuery.pending_event(session).get("choices", [])).size():
			if bool(Advisor.choice_odds(session, i).get("ok", false)):
				pick = i
				break
		if pick == -1:
			return
		_on_option_chosen(pick)
		await _wait_job()
		await _frames(5)
		await _shot(dir, "05-outcome-%d-%d" % [_shots, k], tag)
		await _demo_close_centre()
		k += 1


func _demo_wait_cooldown() -> void:
	var cooldown_ms: int = int(float(_cfg.get("end_turn_cooldown", 0.5)) * 1000.0)
	while Time.get_ticks_msec() - _last_turn_msec < cooldown_ms:
		await get_tree().process_frame


func _demo_close_centre() -> void:
	if _centre.visible:
		_centre.hide_window()
		_on_centre_closed()
		if session.has_pending_event():
			_centre.hide_window()
			turn.window_open = false
	await _frames(5)


## The nearest known place whose dot no bubble covers (a bubble on a place wins the click, per the spec), so the
## demo's real click lands on the place itself.
func _clickable_known_place() -> String:
	var here: Dictionary = GameQuery.here(session)
	var best: String = ""
	var best_d: float = INF
	for p in GameQuery.known_places(session):
		if bool(p.here):
			continue
		if _map.is_place_hidden({"id": str(p.id), "kind": str(p.get("kind", "")), "rec": p}):
			continue
		var at: Vector2 = _map.global_position + _map.tile_to_local(Vector2i(int(p.tile[0]), int(p.tile[1])))
		var covered: bool = false
		for b in _map.visible_bubbles():
			if (b as Control).get_global_rect().grow(4).has_point(at):
				covered = true
		for z in _zones:
			if (z as Control).get_global_rect().has_point(at):
				covered = true
		if covered or not _map.get_global_rect().has_point(at):
			continue
		var d: float = Vector2(int(p.tile[0]) - int(here.tile[0]), int(p.tile[1]) - int(here.tile[1])).length()
		if d < best_d:
			best_d = d
			best = str(p.id)
	return best


func _nearest_known_place() -> String:
	var here: Dictionary = GameQuery.here(session)
	if not here.has("tile"):
		return ""
	var best: String = ""
	var best_d: float = INF
	for p in GameQuery.known_places(session):
		if bool(p.here):
			continue
		var d: float = Vector2(int(p.tile[0]) - int(here.tile[0]), int(p.tile[1]) - int(here.tile[1])).length()
		if d < best_d:
			best_d = d
			best = str(p.id)
	return best


func _wait_job() -> void:
	while _job.is_running() or _job_kind != "":
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(dir: String, name: String, size_tag: String) -> void:
	_shots += 1
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(dir.path_join("%s-%s.png" % [name, size_tag])))


## The person window's Relations action (person.md P5): the relationships page filtered to that person.
func _open_relations_for(person_name: String) -> void:
	_open_window("relationships", "", "", _end_turn)
	var w: RelationshipsWindow = _win.current() as RelationshipsWindow
	if w != null:
		w.preset_search(person_name)


# --- Full screens (hud.md Layout Zones; design/ux/abode-screen.md) ---------------------------------------------------

## Opens full screen [param kind] (the abode, Đạo Đồ, tribulation, succession): Z6 windows and places close; Z1 stays.
func _open_full(kind: String, subject: String = "", section: String = "") -> void:
	if _busy():
		return
	_win.close_panel()
	_panel.close_panel()
	_places.close_panel()
	_tips.close_all()
	var is_compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	_tribulation_screen.compact = is_compact
	_succession_screen.compact = is_compact
	_refining_screen.compact = is_compact
	_refining_screen.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
	_talisman_screen.compact = is_compact
	_talisman_screen.layout_w = get_viewport_rect().size.x
	_dao_do_screen.compact = is_compact
	_dao_do_screen.set_accessibility(
		bool(_settings.value("reduced_motion")) if _settings != null else false,
		(str(_settings.value("colourblind")) == "red_green") if _settings != null else false)
	if _auction_screen != null and is_instance_valid(_auction_screen):
		_auction_screen.compact = is_compact
		_auction_screen.cfg = _wcfg
		_auction_screen.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
		_auction_screen.colourblind = (str(_settings.value("colourblind")) == "red_green") if _settings != null else false
		_auction_screen.apply_stone_format(_stone_format())
	if _settings != null:
		_talisman_screen.apply_player_settings(_settings)
	if _full.open(kind, subject, section):
		_screen_open_id += 1
		_set_zones_shown(false)
		_position_alert_row()
		_refresh_onboarding_hint()
		if kind == "abode" and section != "" and _abode_screen != null and is_instance_valid(_abode_screen) and _abode_screen.has_method("jump_to"):
			_abode_screen.call("jump_to", section)
			_abode_screen.call_deferred("jump_to", section)


## Opens full screen [param kind] directly from a display-only fixture view (screenshot runs).
func _open_full_fixture(kind: String, v: Dictionary) -> void:
	_win.close_panel()
	_panel.close_panel()
	_places.close_panel()
	_tips.close_all()
	var is_compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	_tribulation_screen.compact = is_compact
	_succession_screen.compact = is_compact
	_refining_screen.compact = is_compact
	_talisman_screen.compact = is_compact
	_talisman_screen.layout_w = get_viewport_rect().size.x
	_dao_do_screen.compact = is_compact
	_dao_do_screen.set_accessibility(
		bool(_settings.value("reduced_motion")) if _settings != null else false,
		(str(_settings.value("colourblind")) == "red_green") if _settings != null else false)
	if _auction_screen != null and is_instance_valid(_auction_screen):
		_auction_screen.compact = is_compact
		_auction_screen.cfg = _wcfg
	_full.open_view(kind, v)
	_set_zones_shown(false)
	_position_alert_row()


## True when this Continue playthrough is awaiting succession (ADR-0006: reads via GameQuery only;
## ADR-0011 §5.3: strictly KarmicRules.STATUS_SUCCESSION, no stale "awaiting_succession" alias).
func _needs_succession() -> bool:
	if session == null or _busy():
		return false
	var meta: Dictionary = GameQuery.playthrough_meta(session)
	return str(meta.get("playthrough_status", "")) == KarmicRules.STATUS_SUCCESSION


## True when the active playthrough is in `"ended"` read-only mode (ADR-0011 §5.3).
func _is_ended_playthrough() -> bool:
	if session == null or _busy():
		return false
	var meta: Dictionary = GameQuery.playthrough_meta(session)
	return str(meta.get("playthrough_status", "")) == KarmicRules.STATUS_ENDED


## Builds the read-only TribulationScreen snapshot for [param subject] ("confirm" or "result").
func _tribulation_view(subject: String) -> Dictionary:
	if subject == "confirm":
		var prev: Dictionary = GameQuery.tribulation_preview(session)
		var ch: Dictionary = GameQuery.character(session)
		var bn: Dictionary = Dictionary(ch.get("cultivation", {}).get("bottleneck", {}))
		var bds: Dictionary = Dictionary(ch.get("breakdowns", {}))
		return {
			"mode": "confirm",
			"preview": prev,
			"chance": float(bn.get("chance", -1.0)),
			"backlash": float(bn.get("backlash", 0.0)),
			"pill": str(bn.get("pill", "")),
			"pill_quality": int(bn.get("pill_quality", -1)),
			"talisman": str(bn.get("talisman", "none")),
			"breakthrough_breakdown": Dictionary(bds.get("breakthrough", {})),
			"confirm_bare": bool(_pending_bt_args[0]) if _pending_bt_args.size() > 0 else false,
			"use_talisman": bool(_pending_bt_args[1]) if _pending_bt_args.size() > 1 else true,
			"burn_life": bool(_pending_bt_args[2]) if _pending_bt_args.size() > 2 else false,
		}
	var res: Dictionary = GameQuery.tribulation_result(session)
	if subject == "result" or not res.is_empty():
		res["mode"] = "result"
		return res
	var p2: Dictionary = GameQuery.tribulation_preview(session)
	if bool(p2.get("active", false)):
		return _tribulation_view("confirm")
	return {}


## Hands off a recorded tribulation wave to [FightScreen] for pulse-by-pulse playback.
func _on_tribulation_watch_fight(wave_index: int, fight_data: Dictionary) -> void:
	if _busy():
		return
	var replay: Dictionary = {}
	if fight_data.get("fight") is Dictionary and bool((fight_data.fight as Dictionary).get("ok", false)):
		replay = (fight_data.fight as Dictionary).duplicate(true)
	else:
		replay = _build_tribulation_replay(fight_data)
	_tips.close_all()
	_return_to_tribulation = true
	var title: String = _t("ui.map.heavenly_tribulation", {"p0": str(fight_data.get("header", _t("ui.map.wave", {"p0": (wave_index + 1)})))})
	_fight.open_fight(replay, title)


## Constructs a FightScreen-compatible dictionary from a tribulation wave summary (read-only).
func _build_tribulation_replay(w: Dictionary) -> Dictionary:
	var rows: Array = []
	for raw_r in Array(w.get("log_rows", [])):
		if raw_r is FightLogRow:
			var row: FightLogRow = raw_r as FightLogRow
			rows.append({
				"kind": FightLogRow.Kind.keys()[row.kind].to_lower(),
				"t_ms": row.t_ms,
				"side": row.side,
				"other": row.other,
				"art": str(row.art_id),
				"hit_kind": str(row.hit_kind),
				"values": Array(row.values),
			})
		elif raw_r is Dictionary:
			rows.append((raw_r as Dictionary).duplicate(true))
	var me: Dictionary = GameQuery.player(session)
	var bname: String = str(w.get("boss_name", w.get("boss_id", _t("ui.map.tribulation_boss"))))
	var empty_side := func(nm: String, rlm: String, p: Dictionary) -> Dictionary:
		return {
			"name": nm, "realm": rlm, "roots": "", "portrait": p, "diagram": {}, "diagram_lines": [],
			"arts": [], "wards": [], "shields": [], "body_shield": 0.0, "block": 0.0, "evade": 0.0,
			"crit": 0.0, "reserved": 0.0, "feeds": [], "effects": [], "effect_info": {}, "items": [],
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.0,
				"divine_sense": 0.0, "crit_mult": 1.5, "hregen": 0.0, "healing": 1.0, "power": ""},
		}
	return {
		"ok": true,
		"rows": rows,
		"a": empty_side.call(str(me.get("name", _t("ui.fight.you"))), str(me.get("realm_label", "")), Dictionary(me.get("portrait", {}))),
		"b": empty_side.call(bname, _t("ui.map.heavenly_tribulation_2"), {}),
		"winner": str(w.get("winner", "A")),
		"ending": str(w.get("ending", "knockout")),
		"seconds": float(w.get("seconds", 0.0)),
	}


## Continues after viewing a Heavenly Tribulation result: opens Succession on Continue-mode death, else returns to map.
func _on_tribulation_continue(survived: bool) -> void:
	if not survived and _needs_succession():
		_open_full("succession")
		return
	_close_full()
	if not survived:
		_centre_summary(_t("ui.map.this_life_has_ended"), [_t("ui.map.fallen_under_heavenly_tribulation")])


# --- Display-only Fixtures for Run-and-Observe Screenshots (AC-TK-80..83, AC-CK-18..19) ------------------------------

func _tribulation_confirm_fixture() -> Dictionary:
	var pool: Array = []
	for b in TribulationRules.bosses_for_step(gd, "nguyen_anh_to_hoa_than"):
		var rew: Dictionary = b.get("reward", {}) if b.get("reward") is Dictionary else {}
		var art_names: Array = []
		for ra in Array(b.get("build", {}).get("arts", [])):
			if ra is Dictionary:
				art_names.append(str((ra as Dictionary).get("lib", (ra as Dictionary).get("id", ""))))
		pool.append({
			"id": str(b.get("id", "")),
			"name": str(b.get("name", "")),
			"main_kind": str(b.get("main_kind", "")),
			"weight": float(b.get("weight", 1.0)),
			"boss_pool_mult": float(b.get("boss_pool_mult", 1.0)),
			"off_estimate": float(b.get("off_estimate", 0.0)),
			"ehp_estimate": float(b.get("ehp_estimate", 0.0)),
			"off_shares": Dictionary(b.get("off_shares", {})).duplicate(true),
			"resist": Dictionary(b.get("resist", {})).duplicate(true),
			"arts": art_names,
			"reward_label": str(rew.get("label", str(rew.get("template", "")))),
			"provisional": bool(b.get("provisional", false)),
		})
	return {
		"mode": "confirm",
		"chance": 0.222,
		"backlash": 12.0,
		"pill": "Hóa Thần Đan",
		"pill_quality": 3,
		"talisman": "Phá Cảnh Phù (held)",
		"confirm_bare": false,
		"use_talisman": true,
		"burn_life": false,
		"preview": {
			"enabled": true,
			"active": true,
			"step_id": "nguyen_anh_to_hoa_than",
			"from_realm": "nguyen_anh",
			"to_realm": "hoa_than",
			"wave_count": 3,
			"pool": pool,
			"setup": {
				"realm_index": 3,
				"realm_label": "Nguyên Anh Đại viên mãn",
				"vitality": 0.96,
				"diagram_id": "ngu_hanh_tran",
				"place_id": "pl_1",
				"place_tags": ["vein", "tribulation"],
				"arts": ["iron-spark", "forked-light", "bone-turning-palm", "wind-escape"],
				"talismans": {"loi_phu": 2, "kim_giap_phu": 1},
			},
			"has_escape_art": true,
			"escape_warning": "Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation.",
		},
	}


func _tribulation_result_fixture() -> Dictionary:
	var step: Dictionary = TribulationRules.step_by_id(gd, "nguyen_anh_to_hoa_than")
	var buff: Dictionary = Dictionary(step.get("tempered_buff", {})).duplicate(true)
	var bosses: Array = TribulationRules.bosses_for_step(gd, "nguyen_anh_to_hoa_than")
	var b0: Dictionary = bosses[0] if bosses.size() > 0 else {"id": "tk_kim_loi_ton", "name": "Kim Lôi Tôn (Golden Thunder Sovereign)", "main_kind": "body", "boss_pool_mult": 1.15, "reward": {"kind": "material", "template": "loi_kich_moc", "qty": 3, "rarity": 4, "label": "Lôi Kích Mộc ×3"}}
	var b1: Dictionary = bosses[2] if bosses.size() > 2 else {"id": "tk_thien_hoa_kiem", "name": "Thiên Hỏa Kiếp (Skyfire Tribulation)", "main_kind": "qi", "boss_pool_mult": 1.10, "reward": {"kind": "material", "template": "dia_hoa_tinh", "qty": 4, "rarity": 4, "label": "Địa Hỏa Tinh ×4"}}
	var b2: Dictionary = bosses[4] if bosses.size() > 4 else {"id": "tk_tam_ma_loi_anh", "name": "Tâm Ma Lôi Ảnh (Heart-Demon Thunder Shade)", "main_kind": "soul", "boss_pool_mult": 1.05, "reward": {"kind": "pill", "template": "dinh_than_dan", "qty": 2, "rarity": 4, "label": "Định Thần Đan ×2"}}
	var waves := [
		{
			"wave": 1, "boss_id": str(b0.get("id", "")), "boss_name": str(b0.get("name", "")),
			"main_kind": str(b0.get("main_kind", "body")), "m_eff": float(b0.get("boss_pool_mult", 1.15)), "m_capped": false,
			"start_h": 1.0, "start_q": 1.0, "fight_seed": 1101, "winner": "A", "ending": "knockout",
			"seconds": 21.5, "health_end": 4200.0, "health_max": 6400.0, "qi_end": 1200.0, "qi_max": 2600.0,
			"deciding_layer": 0, "log_rows": [], "cleared": true,
		},
		{
			"wave": 2, "boss_id": str(b1.get("id", "")), "boss_name": str(b1.get("name", "")),
			"main_kind": str(b1.get("main_kind", "qi")), "m_eff": float(b1.get("boss_pool_mult", 1.10)) * 1.5, "m_capped": false,
			"start_h": 0.65625, "start_q": 0.742, "fight_seed": 2202, "winner": "A", "ending": "knockout",
			"seconds": 28.4, "health_end": 2500.0, "health_max": 6400.0, "qi_end": 880.0, "qi_max": 2600.0,
			"deciding_layer": 1, "log_rows": [], "cleared": true,
		},
		{
			"wave": 3, "boss_id": str(b2.get("id", "")), "boss_name": str(b2.get("name", "")),
			"main_kind": str(b2.get("main_kind", "soul")), "m_eff": float(b2.get("boss_pool_mult", 1.05)) * 2.25, "m_capped": false,
			"start_h": 0.3906, "start_q": 0.618, "fight_seed": 3303, "winner": "A", "ending": "knockout",
			"seconds": 36.2, "health_end": 940.0, "health_max": 6400.0, "qi_end": 410.0, "qi_max": 2600.0,
			"deciding_layer": 2, "log_rows": [], "cleared": true,
		},
	]
	var choices := [
		Dictionary(b0.get("reward", {})).duplicate(true),
		Dictionary(b1.get("reward", {})).duplicate(true),
		Dictionary(b2.get("reward", {})).duplicate(true),
	]
	return {
		"mode": "result",
		"tribulation_id": 77421,
		"step_id": "nguyen_anh_to_hoa_than",
		"wave_count": 3,
		"waves_cleared": 3,
		"survived": true,
		"waves": waves,
		"tempered_buff": buff,
		"pending_reward": {"step_id": "nguyen_anh_to_hoa_than", "choices": choices, "buff": buff},
		"reward_choices": choices,
		"reward_claimed": false,
		"notes": ["All 3 waves cleared under Foreseen no-heal rules; full vitality restored on ascension."],
	}


func _codex_fixture(active_book_id: String = "secrets") -> Dictionary:
	var ach_fx: Dictionary = _achievements_fixture()
	var books := [
		{"id": "recipes", "name": "Đan & Khí Phương (Recipes)", "effect": "Known recipes appear in the craft list from day one; materials, skill and odds stay unchanged.", "seen": 2, "known": 4, "total": 6},
		{"id": "variants", "name": "Biến Dị Linh Căn (Variant Roots)", "effect": "Seen: description. Known: formation conditions.", "seen": 2, "known": 1, "total": 3},
		{"id": "secrets", "name": "Bí Cảnh & Bí Mật (Secrets & Hidden Places)", "effect": "Known: lore and candidate regions/sites as rumours (never this game's rolled site).", "seen": 1, "known": 1, "total": 2},
		{"id": "cast", "name": "Nhân Vật Chí (Fixed Cast)", "effect": "Profile and fates across past lives.", "seen": 4, "known": 2, "total": 6},
		{"id": "history", "name": "Cổ Sử (World History)", "effect": "Learned history and uncovered hidden annals readable from the start.", "seen": 1, "known": 3, "total": 4},
		{"id": "techniques", "name": "Công Pháp (Techniques)", "effect": "Requirements and description; never the manual itself.", "seen": 3, "known": 2, "total": 5},
		{"id": "items", "name": "Danh Bảo (Named Items)", "effect": "Requirements and description; never the item itself.", "seen": 2, "known": 1, "total": 3},
		{"id": "beasts", "name": "Linh Thú (Spirit Beasts)", "effect": "Kinds and taming traits.", "seen": 1, "known": 1, "total": 2},
		{"id": "herbs", "name": "Linh Thảo (Herbs)", "effect": "Elements, ages and uses.", "seen": 1, "known": 5, "total": 6},
		{"id": "lives", "name": "Ký Lục Kiếp Trước (Lives)", "effect": "Epitaph, chronicle summary, realm, age and cause of death of every life.", "seen": 0, "known": 2, "total": 2},
		{
			"id": "achievements",
			"name_key": "ui.codex.book.achievements",
			"name": "Achievements (Thành Tựu)",
			"effect": "",
			"counts_for_karma": false,
			"has_known_tier": false,
			"earned": int(ach_fx.get("earned_count", 0)),
			"total": int(ach_fx.get("total", 0)),
		},
	]
	var by_book := {
		"secrets": {
			"id": "secrets",
			"name": "Bí Cảnh & Bí Mật (Secrets & Hidden Places)",
			"effect": "Known: lore and candidate regions/sites as rumours (never this game's rolled site).",
			"seen": 1, "known": 1, "total": 2,
			"entries": [
				{
					"id": "R-1", "book": "secrets", "level": "known", "title": "Hàn Băng Cổ Điện (Ancient Frost Hall)",
					"desc": "An ancient frost-vein sanctum buried beneath northern glaciers, sealed by a Fourth-Order array.",
					"effect": "Known: lore and candidate regions/sites as rumours (never this game's rolled site).",
					"first_year": 1242, "first_life": "Lâm Phong",
					"candidates": [
						{"index": 0, "region_id": 1, "region_name": "Bắc Hàn", "tile": [12, 34]},
						{"index": 1, "region_id": 2, "region_name": "Tuyết Nguyên", "tile": [48, 29]},
						{"index": 2, "region_id": 5, "region_name": "Hàn Sơn", "tile": [71, 63]},
					],
					"candidate_regions": [
						{"region_id": 1, "region_name": "Bắc Hàn"},
						{"region_id": 2, "region_name": "Tuyết Nguyên"},
						{"region_id": 5, "region_name": "Hàn Sơn"},
					],
				},
				{
					"id": "R-3", "book": "secrets", "level": "seen", "title": "U Minh Đạo Tích (Nether Dao Vestige)",
					"desc": "Whispered of by wandering diviners; said to open only after a great storm.",
					"effect": "Known: lore and candidate regions/sites as rumours (never this game's rolled site).",
					"first_year": 1355, "first_life": "Trần Hạo",
				},
			],
		},
		"lives": {
			"id": "lives",
			"name": "Ký Lục Kiếp Trước (Lives)",
			"effect": "Epitaph, chronicle summary, realm, age and cause of death of every life.",
			"seen": 0, "known": 2, "total": 2,
			"entries": [
				{"playthrough_id": "pt_1", "mode": "one_life", "name": "Lâm Phong", "realm_label": "Trúc Cơ Hậu Kỳ", "age": 142.0, "year": 1326, "cause": "Old age", "epitaph": "Walked softly through frost and left three disciples to guard the pass.", "chronicle_summary": "Reached Foundation Establishment; charted Bắc Hàn."},
				{"playthrough_id": "pt_2", "mode": "continue", "name": "Trần Hạo", "realm_label": "Nguyên Anh Đại Viên Mãn", "age": 488.0, "year": 1410, "cause": "Heavenly Tribulation (Wave 3)", "epitaph": "Stood beneath the ninefold thunder without retreating a step.", "chronicle_summary": "Formed Golden Core and Nascent Soul; challenged Deity Transformation."},
			],
		},
	}
	return {
		"active_book": active_book_id,
		"books": books,
		"by_book": by_book,
		"achievements": ach_fx,
		"total_entries": 38,
		"lives_count": 2,
		"notice": "",
	}


func _achievements_fixture() -> Dictionary:
	var earned_records := {
		"truc_co": {"life": "Lâm Phong", "year": 1218, "age": 34},
		"thieu_nien_truc_co": {"life": "Lâm Phong", "year": 1218, "age": 34},
		"ket_dan": {"life": "Trần Hạo", "year": 1345, "age": 92},
		"dan_su": {"life": "Lâm Phong", "year": 1264, "age": 80},
		"ngu_thu": {"life": "Lâm Phong", "year": 1225, "age": 41},
		"tan_tu_ket_dan": {"life": "Trần Hạo", "year": 1345, "age": 92},
		"khai_mo_dao_an": {"life": "Trần Hạo", "year": 1360, "age": 107},
	}
	var fx_store := AchievementStore.new("")
	for aid in earned_records.keys():
		fx_store.earn(aid, earned_records[aid])
	fx_store.meta["hoa_than_root_tiers"] = [1, 3]
	var fx_book := Achievements.new(gd, fx_store)
	var av: Dictionary = GameQuery.achievements_view(null, fx_book)
	av["eligibility"] = {
		"can_earn_normal": true,
		"can_earn_one_life": false,
		"can_earn_tribulation": false,
		"birth_mode": "thien_dinh",
		"cheated": false,
		"playthrough_mode": "one_life",
		"death_reloaded": true,
		"tribulation_enabled": false,
		"reason_entries": [
			{"reason_key": "ui.achievements.eligibility.death_reloaded", "params": {}},
			{"reason_key": "ui.achievements.eligibility.tribulation_off", "params": {}},
		],
		"reasons": [
			"One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked.",
			"Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked.",
		],
	}
	return av


static func _achievement_toast_fixture() -> Array[Dictionary]:
	# 4 unlocks pushed in order: the 4th evicts the oldest so 3 stacked cards show newest on top (hud.md:731).
	return [
		{
			"id": "truc_co",
			"name": "Trúc Cơ Thành Công",
			"desc": "Reach Foundation Establishment (Trúc Cơ).",
			"category": "realms_roots",
			"one_life": false,
			"requires_tribulation": false,
			"life": "Vô Danh",
			"year": 1218,
			"age": 34,
		},
		{
			"id": "thieu_nien_truc_co",
			"name": "Thiếu Niên Trúc Cơ",
			"desc": "Reach Foundation Establishment (Trúc Cơ) by age 45.",
			"category": "realms_roots",
			"one_life": false,
			"requires_tribulation": false,
			"life": "Vô Danh",
			"year": 1218,
			"age": 34,
		},
		{
			"id": "tan_tu_ket_dan",
			"name": "Tán Tu Thành Đan",
			"desc": "Reach Core Formation (Kết Đan) without ever joining a sect (tông môn).",
			"category": "world_ties",
			"one_life": false,
			"requires_tribulation": false,
			"life": "Vô Danh",
			"year": 1272,
			"age": 88,
		},
		{
			"id": "ngu_hanh_ket_dan",
			"name": "Ngũ Hành Viên Mãn",
			"desc": "Reach Core Formation (Kết Đan) with all five basic elements.",
			"category": "realms_roots",
			"one_life": false,
			"requires_tribulation": false,
			"life": "Vô Danh",
			"year": 1272,
			"age": 88,
		},
	]


func _succession_fixture() -> Dictionary:
	var portraits: Array = []
	for pl in [{"id": _here_id()}] + GameQuery.known_places(session):
		for rec in GameQuery.people_at(session, str(pl.id)):
			var pv: Dictionary = GameQuery.person(session, str(rec.id))
			if not pv.is_empty() and pv.get("portrait") is Dictionary:
				portraits.append(Dictionary(pv.portrait))
			if portraits.size() >= 3:
				break
		if portraits.size() >= 3:
			break
	while portraits.size() < 3:
		portraits.append({})
	return {
		"status": KarmicRules.STATUS_SUCCESSION,
		"mode": KarmicRules.MODE_CONTINUE,
		"epitaph": "Here rests Lâm Phong of Băng Tâm Các, who broke through three great realms and tempered his blade against the northern winds before falling at year 1388.",
		"karma": 5,
		"karma_earned": 3,
		"birth_mode": "thien_dinh",
		"total_perks": 8,
		"heirs": [
			{
				"id": "h_lk", "name": "Lâm Tiểu Vũ", "relation": "child", "realm_index": 0,
				"realm_label": "Luyện Khí Tầng 7", "age": 24.0, "sect_id": "s_bt", "sect_name": "Băng Tâm Các",
				"place_id": "p_1", "place_name": "Hàn Sơn Thành", "cost": 0, "affordable": true, "greyed": false,
				"unheld_perks": 8,
				"notable_ties": [{"id": "n1", "name": "Sở Ngọc Hồ", "kinds": ["master"]}],
				"portrait": portraits[0],
			},
			{
				"id": "h_kd", "name": "Lý Thanh Huyền", "relation": "disciple", "realm_index": 2,
				"realm_label": "Kết Đan Sơ Kỳ", "age": 72.0, "sect_id": "s_bt", "sect_name": "Băng Tâm Các",
				"place_id": "p_2", "place_name": "Tuyết Cốc", "cost": 3, "affordable": true, "greyed": false,
				"unheld_perks": 6,
				"notable_ties": [{"id": "n2", "name": "Mạc Vô Trần", "kinds": ["rival"]}],
				"portrait": portraits[1],
			},
			{
				"id": "h_na", "name": "Chu Vô Nhai", "relation": "child & disciple", "realm_index": 3,
				"realm_label": "Nguyên Anh Sơ Kỳ", "age": 186.0, "sect_id": "s_bt", "sect_name": "Băng Tâm Các",
				"place_id": "p_3", "place_name": "Thiên Xu Phong", "cost": 6, "affordable": false, "greyed": true,
				"unheld_perks": 5,
				"notable_ties": [{"id": "n3", "name": "Băng Tâm Lão Tổ", "kinds": ["kin"]}],
				"portrait": portraits[2],
			},
		],
		"lineage": {
			"sect_id": "s_bt", "sect_name": "Băng Tâm Các", "sect_alive": true,
			"clan_region_id": "r_1", "clan_surname": "Lâm", "clan_available": true,
			"cost": 3, "affordable": true,
		},
		"origins": Array(gd.attributes().get("origins", [])).duplicate(true),
		"rebirth_years": KarmicRules.rebirth_years(gd),
		"rebirth_seasons": KarmicRules.rebirth_seasons(gd),
		"perk_extra_max": KarmicRules.perk_extra_max(gd),
	}


func _event_card_fixture() -> Dictionary:
	var ev := {
		"id": "st_vanhac_2",
		"kind": "story",
		"story_name": "Bản Nhạc Không Chữ",
		"story_stage": "Giai đoạn 2 · Phục kích Tùng Đào",
		"followup_of": "Dư âm bến Ngư Ca",
		"title": "Hẻm Núi Tùng Đào — Kẻ Cũ Chặn Đường",
		"text": "Giữa rừng thông sương phủ, Lục Vô Tâm (Trúc Cơ Trung Kỳ) cùng hai tên đồ đệ Lạc Hà Phái bất ngờ vây kín lối mòn. Hắn lạnh giọng đòi lại quyển cổ phổ không chữ mà ngươi tìm thấy ở bến Ngư Ca.",
		"choices": [
			{
				"label": "Vận thần thức soi thấu trận pháp mai phục rồi phá vòng vây",
				"affordable": true,
				"disable_reason": "",
				"trait_badge": "",
				"always_costs": [],
				"check": {"type": "stat", "stat": "than_thuc", "difficulty": 50},
				"check_breakdown": {
					"type": "stat",
					"stat": "than_thuc",
					"difficulty": 50.0,
					"chance": 0.60,
					"lines": ["Thần thức cơ bản: 60", "Độ khó kiểm tra: 50", "Khí vận (50): +0%", "Xác suất thành công: 60%"],
				},
				"fight_odds": {},
				"situation": "foreseen",
				"outcome_summary": "Thành công: +180 tu vi, mở manh mối N-lang_dao-03 | Thất bại: -15% khí huyết",
				"hidden": false,
				"deadly": false,
			},
			{
				"label": "Rút kiếm nghênh chiến trực diện với Lục Vô Tâm",
				"affordable": true,
				"disable_reason": "",
				"trait_badge": "sword_heart",
				"trait_label": "Kiếm Tâm",
				"always_costs": [{"type": "khi_huyet_loss_pct", "amount": 5}],
				"check": {"type": "combat", "enemy": "npc_luc_vo_tam", "situation": "ambush", "mercy_allowed": true},
				"check_breakdown": {},
				"fight_odds": {
					"enemy_id": "npc_luc_vo_tam",
					"enemy_name": "Lục Vô Tâm",
					"chance": 0.58,
					"player_power": 142.0,
					"enemy_power": 128.0,
					"situation": "ambush",
				},
				"situation": "ambush",
				"outcome_summary": "Thành công: +240 linh thạch (túi đối thủ), Định đoạt sinh tử | Thất bại: trọng thương",
				"hidden": false,
				"deadly": false,
			},
			{
				"label": "Liều mình lao xuống vực sương mù phía sau để cắt đuôi",
				"affordable": true,
				"disable_reason": "",
				"trait_badge": "",
				"always_costs": [],
				"check": {"type": "none"},
				"check_breakdown": {},
				"fight_odds": {},
				"situation": "foreseen",
				"outcome_summary": "",
				"hidden": true,
				"deadly": true,
			},
			{
				"label": "Thương lượng bằng ám hiệu bí mật của thương hội",
				"affordable": true,
				"disable_reason": "",
				"trait_badge": "",
				"always_costs": [],
				"check": {"type": "none"},
				"check_breakdown": {},
				"fight_odds": {},
				"situation": "foreseen",
				"outcome_summary": "",
				"hidden": true,
				"deadly": false,
			},
			{
				"label": "Dùng 500 linh thạch mua đường thoát thân ngay lập tức",
				"affordable": false,
				"disable_reason": "Không đủ linh thạch (cần 500 LT, hiện có 120 LT)",
				"trait_badge": "",
				"always_costs": [{"type": "linh_thach", "amount": -500}],
				"check": {"type": "none"},
				"check_breakdown": {},
				"fight_odds": {},
				"situation": "foreseen",
				"outcome_summary": "Chi phí: -500 LT | Thoát khỏi vòng vây an toàn",
				"hidden": false,
				"deadly": false,
			},
		],
	}
	var odds := [
		{"ok": true, "chance": 0.60, "text": "Thần thức 60 vs 50 (Khí vận 50 -> 60%)", "reason": ""},
		{"ok": true, "chance": 0.58, "text": "Giao đấu: chiến lực 142 vs 128 (Phục kích)", "reason": ""},
		{"ok": true, "chance": -1.0, "text": "Không kiểm tra — kết quả ẩn, nguy cơ tử vong", "reason": ""},
		{"ok": true, "chance": -1.0, "text": "Không kiểm tra — kết quả ẩn", "reason": ""},
		{"ok": false, "chance": -1.0, "text": "", "reason": "Không đủ linh thạch (cần 500 LT, hiện có 120 LT)"},
	]
	return {"event": ev, "odds": odds}


func _event_mercy_fixture() -> Dictionary:
	return {
		"title": "Hẻm Núi Tùng Đào — Kết Cục Giao Đấu",
		"check_line": "◆ Giao đấu · Thắng lợi trước Lục Vô Tâm (Tỉ lệ 58% · Phục kích / ambush)",
		"outcome_text": "Kiếm quang xuyên qua màn sương, chém vỡ hộ thân linh phù của Lục Vô Tâm. Hắn quỳ sụp trên phiến đá xanh, pháp bảo vỡ nát, miệng trào máu tươi nhưng vẫn trừng mắt nhìn ngươi không chịu khuất phục.",
		"effect_lines": [
			"Thu được +180 linh thạch từ túi trữ vật của Lục Vô Tâm (other_purse).",
			"Khí huyết tiêu hao -12% do trúng đòn phục kích đầu trận.",
			"Hảo cảm với Tùng Đào Sơn tăng +8; manh mối 'Bản Nhạc Không Chữ' tiến sang Giai đoạn 3.",
		],
		"mercy_info": {
			"mercy_pending": true,
			"mercy_target_id": "npc_luc_vo_tam",
			"mercy_target_name": "Lục Vô Tâm",
		},
	}


func _quests_offer_fixture() -> Dictionary:
	return {
		"active_cap": 3,
		"active": [],
		"board": [],
		"completed": [],
		"stories": [
			{
				"id": "st_inst_1",
				"story_id": "story_van_hac_unwritten_canon",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"last_event": "Hẻm Núi Tùng Đào",
				"budget_left": 540,
				"items_left": 2,
				"timeout_left": 18,
			},
		],
		"gain_total_w": 48.0,
		"gain_cap_w": 48.0,
		"can_gain_boon": false,
		"offers": [
			{
				"id": "q_offer_major_01",
				"name": "Đòi Lại Cổ Phổ Vạn Hác Tông",
				"tier": "major",
				"offer_kind": "sect",
				"state": "offered",
				"offerer_id": "npc_vi_thanh_am",
				"offerer_name": "Vi Thanh Âm (Trưởng lão Vạn Hác Tông)",
				"adversary_id": "npc_luc_vo_tam",
				"adversary_name": "Lục Vô Tâm (Lạc Hà Phái)",
				"place_id": "p_vanhac",
				"place_name": "Vạn Hác Sơn",
				"source_fact": {
					"kind": "grudge",
					"text": "Lục Vô Tâm đánh úp đoàn hộ tống cổ phổ của Vạn Hác Tông tại Hắc Phong Cốc mùa Thu trước.",
				},
				"stake_text": "Nếu cổ phổ lọt vào tay Lạc Hà Phái, đại trận hộ sơn của Vạn Hác Tông sẽ bị nhìn thấu.",
				"offer_text": ["Vi Thanh Âm khẩn khoản ủy thác ngươi lần theo dấu vết từ Hắc Phong Cốc, đoạt lại cổ phổ và đánh gục kẻ chủ mưu trước khi đại hội tông môn khai mở."],
				"deadline": 24,
				"budget": {
					"S_plan": 8,
					"B": 640,
					"stage_pays": [48, 48, 96, 448],
					"final_pay": 448,
					"cash_max": 128,
					"deliver_max": 320,
				},
				"stage_1": {
					"kind": "visit",
					"title": "Dò hỏi chứng nhân tại bến Ngư Ca",
					"place_id": "p_nguca",
					"place_name": "Bến Ngư Ca",
					"window": 3,
					"description": "Gặp lão lái đò tại Bến Ngư Ca để xác định hướng rút lui của Lạc Hà Phái (không tốn lượt mùa).",
				},
				"later_stages": [
					{"stage": 2, "kind": "deliver", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"},
					{"stage": 3, "kind": "defeat", "place_id": "p_hacphong", "place_name": "Hắc Phong Cốc"},
					{"stage": 4, "kind": "event", "place_id": "p_vanhac", "place_name": "Vạn Hác Sơn"},
				],
				"outcomes": [
					{"on": "completed", "role": "offerer", "effect": "wealth", "amount": 240},
					{"on": "completed", "role": "adversary", "effect": "injury", "amount": 0.25},
					{"on": "completed", "role": "offerer_sect", "effect": "standing", "amount": 8},
					{"on": "failed", "role": "offerer_sect", "effect": "standing", "amount": -6},
				],
				"has_lasting_gain": true,
				"can_gain_boon": false,
			},
		],
	}


func _quests_journal_fixture() -> Dictionary:
	return {
		"active_cap": 3,
		"gain_total_w": 16.0,
		"gain_cap_w": 48.0,
		"can_gain_boon": true,
		"active": [
			{
				"id": "q_act_01",
				"name": "Hộ Tống Linh Thảo Qua Hắc Phong Cốc",
				"tier": "ordinary",
				"offer_kind": "person",
				"state": "active",
				"stage": 2,
				"stage_count": 4,
				"offerer_id": "npc_so_ngoc_ho",
				"offerer_name": "Sở Ngọc Hồ",
				"place_id": "p_thanhvan",
				"place_name": "Thanh Vân Thành",
				"seasons_left": 2,
				"remaining_s_i": 4,
				"tight_deadline_warn": true,
				"budget": {"B": 360, "S_plan": 6},
				"paid_total": 45,
				"current_stage": {
					"kind": "mission",
					"title": "Áp tiêu dược liệu vượt đèo sương",
					"place_id": "p_hacphong",
					"place_name": "Hắc Phong Cốc",
					"description": "Dành 1 mùa hộ tống đoàn xe linh thảo qua Hắc Phong Cốc (0 thu nhập nhiệm vụ ngoài ngân sách ủy thác).",
				},
				"later_stages": [
					{"stage": 3, "kind": "deliver", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"},
					{"stage": 4, "kind": "event", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"},
				],
			},
			{
				"id": "q_act_02",
				"name": "Tìm Mảnh Trận Bàn Thất Lạc",
				"tier": "errand",
				"offer_kind": "board",
				"state": "orphaned",
				"stage": 2,
				"stage_count": 2,
				"offerer_id": "npc_dead_elder",
				"offerer_name": "Trần Hạc Niên (đã tọa hóa)",
				"place_id": "p_tungha",
				"place_name": "Tùng Hạ Thị",
				"seasons_left": 5,
				"remaining_s_i": 1,
				"tight_deadline_warn": false,
				"budget": {"B": 140, "S_plan": 2},
				"paid_total": 20,
				"current_stage": {
					"kind": "deliver",
					"title": "Nộp mảnh trận bàn cho người thừa kế di sản",
					"place_id": "p_tungha",
					"place_name": "Tùng Hạ Thị",
					"description": "Chủ ủy thác đã qua đời. Hoàn thành vẫn nhận 50% phần chưa trả từ di sản, hoặc bỏ ủy thác không bị phạt.",
				},
				"later_stages": [],
			},
		],
		"offers": [
			{
				"id": "q_off_mini",
				"name": "Thu Thập Băng Tâm Thảo",
				"tier": "errand",
				"offer_kind": "person",
				"state": "offered",
				"offerer_name": "Mạc Quy Khư",
				"place_name": "Bắc Hàn Thị",
				"deadline": 10,
				"budget": {"B": 120, "stage_pays": [36, 84], "final_pay": 84, "cash_max": 24, "deliver_max": 60, "S_plan": 2},
				"stage_1": {"kind": "deliver", "title": "Giao 2 gốc Băng Tâm Thảo", "place_name": "Bắc Hàn Thị", "window": 2, "description": "Thu thập và giao nộp dược thảo băng hệ."},
				"later_stages": [],
				"outcomes": [],
			},
		],
		"board": [
			{"id": "qb_1", "name": "Dọn Yêu Thú Quanh Mỏ Quặng", "tier": "errand", "offer_kind": "board", "offerer_name": "Bảng ủy thác Tùng Hạ", "place_name": "Tùng Hạ Thị", "deadline": 8, "budget": {"B": 110, "stage_pays": [33, 77], "final_pay": 77, "cash_max": 22, "deliver_max": 55, "S_plan": 2}, "stage_1": {"kind": "defeat", "title": "Đuổi bầy Xích Hỏa Lang", "place_name": "Mỏ Xích Thạch", "window": 2, "description": "Đánh bại đầu đàn yêu thú."}, "later_stages": [], "outcomes": []},
			{"id": "qb_2", "name": "Đưa Thư Tới Thanh Vân Sơn", "tier": "errand", "offer_kind": "board", "offerer_name": "Bảng ủy thác Tùng Hạ", "place_name": "Tùng Hạ Thị", "deadline": 10, "budget": {"B": 90, "stage_pays": [27, 63], "final_pay": 63, "cash_max": 18, "deliver_max": 45, "S_plan": 1}, "stage_1": {"kind": "visit", "title": "Chuyển mật thư", "place_name": "Thanh Vân Sơn", "window": 2, "description": "Trao thư tận tay chấp sự."}, "later_stages": [], "outcomes": []},
			{"id": "qb_3", "name": "Luyện Lô Tụ Khí Đan", "tier": "ordinary", "offer_kind": "board", "offerer_name": "Bảng ủy thác Tùng Hạ", "place_name": "Tùng Hạ Thị", "deadline": 14, "budget": {"B": 220, "stage_pays": [66, 154], "final_pay": 154, "cash_max": 44, "deliver_max": 110, "S_plan": 3}, "stage_1": {"kind": "craft", "title": "Luyện chế Tụ Khí Đan mới", "place_name": "Tùng Hạ Thị", "window": 3, "description": "Luyện sau khi nhận phiếu."}, "later_stages": [{"stage": 2, "kind": "deliver", "place_name": "Tùng Hạ Thị"}], "outcomes": []},
		],
		"completed": [],
		"stories": [
			{
				"id": "st_inst_1",
				"story_id": "story_van_hac_unwritten_canon",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"last_event": "Hẻm Núi Tùng Đào",
				"budget_left": 540,
				"items_left": 2,
				"timeout_left": 18,
			},
			{
				"id": "st_inst_2",
				"story_id": "story_lang_dao_toll",
				"name": "Lệ Phí Bến Ngư Ca",
				"stage": "s1_ledger",
				"stage_label": "Giai đoạn 1 · Sổ sách thất lạc",
				"last_event": "Bến Ngư Ca",
				"budget_left": 320,
				"items_left": 1,
				"timeout_left": 14,
			},
		],
	}


func _outliner_quests_fixture() -> Dictionary:
	return {
		"people": [
			{"id": "p_so", "name": "Sở Ngọc Hồ", "alive": true, "place": "Thanh Vân Thành", "travelling": false, "attitude": 42, "band": "warm", "realm": "Kết Đan Sơ Kỳ"},
		],
		"home": {"id": "p_home", "name": "Tùng Hạ Thị", "here": true, "seasons": 0.0},
		"seat": {},
		"event": {},
		"quests": [
			{
				"id": "q_act_01",
				"name": "Hộ Tống Linh Thảo Qua Hắc Phong Cốc",
				"tier": "ordinary",
				"state": "active",
				"stage": 2,
				"stage_count": 4,
				"current_kind": "mission",
				"target_place": "Hắc Phong Cốc",
				"seasons_left": 2,
				"tight_deadline_warn": true,
			},
		],
		"stories": [
			{
				"id": "st_inst_1",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"budget_left": 540,
			},
		],
	}


func _news_chronicle_fixture() -> Dictionary:
	return {
		"annals_uncovered": [
			{
				"id": "ev_hist_langdao_03",
				"year": 942,
				"season": 2,
				"type": "tale",
				"text": "Hơn ba trăm năm trước, bến Ngư Ca từng bị nội ứng Lãng Đạo Tông cấu kết cùng Lạc Hà Phái thu thuế ngầm suốt bảy mùa liền; sổ mật được giấu dưới cột đá bến cũ nay đã bị ngươi phanh phui trước tông môn.",
				"data": {
					"id": "N-lang_dao-03",
					"title": "Án Thuế Ngầm Bến Ngư Ca",
					"tier": "annal",
					"secret": false,
					"uncovered": true,
				},
			},
		],
		"news": [
			{
				"id": "ev_news_1",
				"year": 1204,
				"season": 1,
				"type": "story",
				"text": "Sở Ngọc Hồ giao đấu bất phân thắng bại với trưởng lão Lạc Hà Phái tại Thanh Vân Thành để bảo vệ lô dược liệu mùa Hạ.",
				"data": {
					"newsworthy": true,
					"narration": "Tin tức lan khắp ba vùng lân cận; giá linh thảo tại Thanh Vân Thành tăng nhẹ.",
				},
			},
			{
				"id": "ev_news_2",
				"year": 1204,
				"season": 0,
				"type": "story",
				"text": "Mạc Quy Khư xuất quan sớm tại Bắc Hàn Thị sau khi phát hiện dấu vết dị động ở cổ trận phía Bắc.",
				"data": {
					"newsworthy": false,
					"narration": "Người quen của bạn tại Bắc Hàn gửi lời nhắc hãy thận trọng nếu đi qua vùng băng nguyên.",
				},
			},
			{
				"id": "ev_news_3",
				"year": 1203,
				"season": 3,
				"type": "story",
				"text": "Bí cảnh Thiết Mã Cảnh khép cửa sau kỳ mở ba năm; hai đệ tử Vạn Hác Tông mang được tàn phiến trận đồ trở về.",
				"data": {
					"newsworthy": true,
					"narration": "Đại hội luận kiếm mùa Xuân tới dự kiến thu hút đông đảo tu sĩ Trúc Cơ.",
				},
			},
		],
	}


func _on_refining_back(ret_to: String) -> void:
	if ret_to == "abode":
		_refining_screen.return_to = "map"
		_open_full("abode")
	else:
		_close_full()


func _on_talisman_back(ret_to: String) -> void:
	if ret_to == "abode":
		_talisman_screen.return_to = "map"
		_open_full("abode")
	elif ret_to == "inventory":
		_talisman_screen.return_to = "map"
		_close_full()
		_open_window("inventory", "", "", _end_turn)
	else:
		_close_full()


func _on_talisman_focus_selected(focus_kind: String, params: Dictionary) -> void:
	if focus_kind != TurnController.FOCUS_DRAW_TALISMAN:
		return
	if not turn.choose_draw_talisman(params):
		var chk: Dictionary = turn.can_do(TurnController.FOCUS_DRAW_TALISMAN)
		_talisman_screen.show_refusal(str(chk.get("reason", "Cannot set talisman draw focus right now.")))
		return
	_close_full()
	_toast_or_note("Season Focus set: %s" % turn.focus_label())


func _close_full() -> void:
	if _full.visible and _full.current() is _RefiningWindow and (_full.current() as _RefiningWindow).return_to_target() == "abode":
		(_full.current() as _RefiningWindow).return_to = "map"
		_open_full("abode")
		return
	_full.close_screen()
	_set_zones_shown(true)
	_position_alert_row()
	_refresh()
	_end_turn.grab_focus()


## A link inside a full screen: the screen closes and the window opens on the map.
## Never navigates to Z6 from inside AuctionHouse (hud.md:219-222, AC-UX-MK-11).
func _on_full_open(kind: String, subject: String, section: String) -> void:
	if _full.visible and _full.current() is AuctionHouse:
		return
	if _full.has_kind(kind):
		_open_full(kind, subject, section)
		return
	_close_full()
	_open_window(kind, subject, section, _end_turn)


# --- Outliner (design/ux/outliner.md) --------------------------------------------------------------------------------

## The pins' key: one list per world and player ("<seed>:<player id>").
func _world_key() -> String:
	return "%d:%s" % [GameQuery.world_seed(session), str(GameQuery.player(session).get("id", ""))]


func _refresh_outliner() -> void:
	if _busy() or _pins == null:
		return
	var compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	# the player's setting wins; the compact layout only collapses it while the setting has never been touched
	_outliner.set_open(bool(_settings.value("outliner_open")) and not (compact and not _settings_touched("outliner_open")))
	var pin_list: Array = _pins.pins(_world_key())
	var ov: Dictionary = GameQuery.outliner(session, pin_list)
	var bv: Dictionary = GameQuery.beasts(session)
	var comp_rows: Array = []
	var owned_beast_ids: Dictionary = {}
	for raw_b in Array(bv.get("beasts", [])):
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var bid: String = str(b.get("id", ""))
		owned_beast_ids[bid] = true
		if pin_list.has(bid):
			var status_s: String = _t("ui.map.dead") if not bool(b.get("alive", true)) else (_t("ui.map.active") if bool(b.get("active_in_combat", false)) else _t("ui.map.benched"))
			var inj: int = int(b.get("injured_seasons", 0))
			var loy: int = int(b.get("loyalty", 100))
			var warn_b: bool = inj > 0 or loy < 50 or not bool(b.get("alive", true))
			var sum_s: String = "%s · %s %d" % [str(b.get("realm_label", "")), _t("ui.map.loyalty"), loy]
			if inj > 0:
				sum_s += " · " + _t("ui.map.injured_s", {"p0": inj})
			comp_rows.append({
				"kind": "beast",
				"id": bid,
				"pin_id": bid,
				"name": str(b.get("name", bid)),
				"badge": status_s,
				"summary": sum_s,
				"warn": warn_b,
			})
	for raw_c in Array(bv.get("colonies", [])):
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		var cid: String = str(c.get("id", ""))
		var cpin: String = OutlinerPins.colony_pin_id(cid)
		if pin_list.has(cpin):
			var mode_s: String = str(c.get("mode", "active"))
			var cnt: int = int(c.get("count", 0))
			var dep: int = int(c.get("deploy_count", 0))
			var warn_c: bool = bool(c.get("heirloom_locked", false)) or mode_s == "dormant"
			comp_rows.append({
				"kind": "colony",
				"id": cid,
				"pin_id": cpin,
				"name": str(c.get("name", cid)),
				"badge": "×%d" % cnt,
				"summary": "%s · %s %d" % [mode_s.capitalize(), _t("ui.map.deploy"), dep],
				"warn": warn_c,
			})
	if not comp_rows.is_empty():
		ov["companions"] = comp_rows
		ov["people"] = Array(ov.get("people", [])).filter(func(p): return not (p is Dictionary and owned_beast_ids.has(str((p as Dictionary).get("id", "")))))
	_outliner.show_view(ov)
	_layout_right_rail.call_deferred()


func _settings_touched(key: String) -> bool:
	return _settings != null and _settings.is_stored(key)


## Pins or unpins [param id] (the person window's Pin, the companions window's Pin, the outliner's ×).
func _on_pin(id: String, on: bool) -> void:
	if _pins == null or session == null:
		return
	if on and not _pins.pin(_world_key(), id):
		_toast_or_note(_t("ui.map.outliner_full_pins_max", {"p0": _pins.max_pins}))
	elif not on:
		_pins.unpin(_world_key(), id)
	_refresh_outliner()
	if _person_shown() == id or (_win.visible and _win.current_kind() == "beasts"):
		_win.refresh()


func _on_beasts_material_picker_requested(target_kind: String, target_id: String) -> void:
	if _busy() or turn.resolving or session == null or _mat_picker == null:
		return
	var data: Dictionary = GameQuery.companion_materials(session, target_kind, target_id)
	if data.is_empty():
		_toast_or_note(_t("ui.map.cannot_inspect_materials_right_now"))
		return
	var ctx: Dictionary = {}
	if target_kind == "beast":
		ctx["title"] = _t("ui.map.advance_spirit_beast_realm")
		ctx["subtitle"] = _t("ui.map.select_eligible_materials_spends_1_season")
	else:
		ctx["title"] = _t("ui.map.devouring_evolution_insect_colony")
		ctx["subtitle"] = _t("ui.map.select_eligible_materials_spends_1_season")
	var opener_ctl: Control = get_viewport().gui_get_focus_owner()
	_mat_picker.call("open_picker", data, ctx, opener_ctl if opener_ctl != null else _end_turn)
	_process_dim()


func _on_material_picker_committed(target_kind: String, target_id: String, material_selection: Array) -> void:
	_process_dim()
	var act_name: String = "advance_beast" if target_kind == "beast" else "evolve_swarm"
	_on_window_action("beasts", act_name, [target_id, material_selection])


func _on_material_picker_cancelled() -> void:
	_process_dim()


func _on_beasts_natal_decision_requested(spec: Dictionary) -> void:
	if _z7_modal_holder == null:
		return
	_close_z7_companion_modals()
	_z7_modal_opener = get_viewport().gui_get_focus_owner()
	var modal: PanelContainer = _BeastsWindow.build_natal_decision_modal(
		spec,
		func(action: String, args: Array) -> void:
			_close_z7_companion_modals()
			_on_window_action("beasts", action, args),
		func() -> void:
			_close_z7_companion_modals()
	)
	_z7_modal_holder.add_child(modal)
	_z7_modal_holder.visible = true
	_process_dim()


func _close_z7_companion_modals() -> void:
	if _mat_picker != null and _mat_picker.visible:
		_mat_picker.call("close_picker")
	if _z7_modal_holder != null:
		for ch in _z7_modal_holder.get_children():
			_z7_modal_holder.remove_child(ch)
			ch.queue_free()
		_z7_modal_holder.visible = false
	var opener: Control = _z7_modal_opener
	_z7_modal_opener = null
	_process_dim()
	if opener != null:
		_focus_control_if_valid.call_deferred(opener)


func _focus_control_if_valid(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()


func _sect_beast_hall_view(sv: Dictionary, sc_d: Dictionary) -> Dictionary:
	var cfg_b: Dictionary = gd.file("creatures_linh_thu") if (gd != null and gd.registry.has_file("creatures_linh_thu")) else {}
	var econ: Dictionary = Dictionary(cfg_b.get("economy", {}))
	var min_standing: int = int(econ.get("sect_hall_min_standing", 10))
	var mult: float = float(econ.get("sect_hall_price_mult", 1.2))
	var base_val: int = int(econ.get("starter_base_value_lt", 120))
	var price_lt: int = int(roundf(float(base_val) * mult))
	var standing: int = int(Dictionary(sv.get("you", {})).get("standing", Dictionary(sv.get("join", {})).get("standing", 0)))
	var snap: Dictionary = StateSnapshot.take(session)
	var sect_id: String = str(sc_d.get("id", ""))
	var bought_list: Array = Array(snap.get("sect_beast_hall_bought", []))
	return {
		"min_standing": min_standing,
		"standing": standing,
		"bought": bought_list.has(sect_id),
		"price_lt": price_lt,
		"stones": float(snap.get("linh_thach", 0.0)),
		"offers": [
			{"kind": "beast_egg", "name": _t("ui.map.starter_spirit_beast_egg_t0"), "price_lt": price_lt, "summary": _t("ui.map.tier_0_spirit_beast_egg_hatch_in_inventory_1")},
			{"kind": "insect_brood", "name": _t("ui.map.starter_spirit_insect_brood_t0"), "price_lt": price_lt, "summary": _t("ui.map.tier_0_spirit_insect_brood_hatch_in_inventor")},
		],
	}


## A place row: the map centres on it and its details open (hud.md element 6: "a click centres the map or opens the
## window").
func _on_outliner_place(id: String) -> void:
	var p: Dictionary = GameQuery.place(session, id)
	if p.has("tile"):
		_map.centre_on(Vector2i(int(p.tile[0]), int(p.tile[1])))
	_open_place_details(id)


## Opens the next mark of the Đạo Đồ plan as a job (each is adjacent to the open set by construction).
func _next_tree_step() -> void:
	if _tree_queue.is_empty() or _busy():
		return
	var id: int = int(_tree_queue.pop_front())
	_on_window_action("dao_do", "tree_step", [id])


## Hides the HUD zones below Z1 while a full screen is up (hud.md: it replaces the map and every zone but Z1), so no
## hidden control (End turn) can take keyboard focus behind it.
func _set_zones_shown(on: bool) -> void:
	for z in _zones:
		if z != _z1 and z is Control:
			(z as Control).visible = on
	var note: Node = get_node_or_null("GreyboxNote")
	if note is Control:
		(note as Control).visible = on and (note as Label).text != ""
	_mode_legend.visible = on and (_active_map_mode == "development" or _active_map_mode == "goods")
	if _gp_banner != null and is_instance_valid(_gp_banner):
		_gp_banner.visible = on and not _gp_banner_active.is_empty()


# --- M2 Guidance Layer: Z1a Alerts, Z5 Escalation, Onboarding Hints, Event Prep & Multi-Season ---------------------

func _refresh_guidance_hud(snap: Dictionary) -> void:
	if session == null or _busy():
		return
	var raw_alerts: Array = Advisor.alerts(session)
	if not _gp_session_alerts.is_empty():
		_refresh_gp_alerts_locale()
		var gp_warns: Array = []
		var gp_opps: Array = []
		for g_al in _gp_session_alerts:
			var gcopy: Dictionary = (g_al as Dictionary).duplicate(true)
			if str(gcopy.get("group", "opportunity")) == "warning":
				gp_warns.append(gcopy)
			else:
				gp_opps.append(gcopy)
		var merged_alerts: Array = []
		var inserted_warns: bool = false
		for raw_a in raw_alerts:
			if raw_a is Dictionary and str((raw_a as Dictionary).get("group", "opportunity")) == "opportunity" and not inserted_warns:
				merged_alerts.append_array(gp_warns)
				inserted_warns = true
			merged_alerts.append(raw_a)
		if not inserted_warns:
			merged_alerts.append_array(gp_warns)
		merged_alerts.append_array(gp_opps)
		raw_alerts = merged_alerts
	_last_alerts = raw_alerts.duplicate(true)
	var filtered: Array = []
	var reminders: Array = []
	for raw_a in raw_alerts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var grp: String = str(a.get("group", "opportunity"))
		var kind: String = str(a.get("kind", ""))
		var is_blk: bool = (grp == "blocking")
		if not is_blk and (bool(_snoozed_alert_ids.get(aid, false)) or bool(_muted_alert_kinds.get(kind, false))):
			continue
		filtered.append(a)
		if not is_blk and int(a.get("escalate_seasons", 0)) == 0:
			reminders.append(a)
	var vw: float = get_viewport_rect().size.x
	var rail_right_guard: float = 84.0 if _rail_compact else 244.0
	var cart_x: float = _cartouche.get_global_rect().position.x if _cartouche.is_inside_tree() else 0.0
	var cart_left: float = cart_x if cart_x > 120.0 else (vw - rail_right_guard)
	var avail_w: float = maxf(180.0, minf(cart_left, vw - rail_right_guard) - 120.0)
	_alert_row.show_alerts(raw_alerts, _is_compact(), avail_w, _snoozed_alert_ids, _muted_alert_kinds)
	_position_alert_row()
	if turn != null:
		turn.reminder_alerts = reminders
		_evaluate_check_focus_escalation(snap, raw_alerts)
	_refresh_onboarding_hint()


func _position_alert_row() -> void:
	if not is_inside_tree():
		return
	if _full != null:
		_full.offset_top = BAR_TOP + _bar_h + 20.0
	if not _alert_row.visible:
		return
	if _full != null and _full.visible:
		_alert_row.z_index = 0
		return
	_alert_row.reset_size()
	var w: float = maxf(_alert_row.size.x, _alert_row.get_combined_minimum_size().x)
	_alert_row.offset_left = -w * 0.5
	_alert_row.offset_right = w * 0.5
	_alert_row.offset_top = BAR_TOP + _bar_h + float(_cfg.get("alert_row_gap", 6))
	var rail_right_guard: float = 84.0 if _rail_compact else 244.0
	var vw: float = get_viewport_rect().size.x
	var limit: float = minf(_cartouche.get_global_rect().position.x, vw - rail_right_guard) - 8.0
	var right: float = vw * 0.5 + w * 0.5
	if right > limit:
		var shift: float = right - limit
		_alert_row.offset_left -= shift
		_alert_row.offset_right -= shift
	# Keep Z1a clear of open Z6 windows (e.g. wide CharacterWindow Combat/Formation tab).
	if _win != null and _win.visible:
		var win_right: float = _win.get_global_rect().end.x + 10.0
		var cur_left: float = vw * 0.5 + _alert_row.offset_left
		if cur_left < win_right:
			if win_right + w <= limit:
				var push_r: float = win_right - cur_left
				_alert_row.offset_left += push_r
				_alert_row.offset_right += push_r
				_alert_row.z_index = 35
			else:
				_alert_row.z_index = 0
		else:
			_alert_row.z_index = 35
	else:
		_alert_row.z_index = 35


func _evaluate_check_focus_escalation(snap: Dictionary, alerts_list: Array) -> void:
	if turn == null or session == null:
		return
	turn.check_focus_reason = ""
	turn.check_focus_alert_id = ""
	if _is_ended_playthrough() or session.has_pending_event() or session.has_pending_mercy():
		return
	# 1) Escalated Z1a alerts (ignored >= escalate_seasons; unmuted)
	var esc: Array = Advisor.escalated_alerts(alerts_list, _ignored_alert_seasons, _muted_alert_kinds)
	if not esc.is_empty():
		var top: Dictionary = esc[0] as Dictionary
		var aid: String = str(top.get("id", ""))
		turn.check_focus_alert_id = aid
		turn.check_focus_reason = str(top.get("summary", _t("ui.map.urgent_alert")))
		return
	# 2) Once-per-bottleneck stop (ADR-0007 Phase C)
	var res: Dictionary = GameQuery.resources(session)
	var at_bn: bool = bool(res.get("held", false))
	if at_bn and not _once_per_bottleneck and not bool(_muted_alert_kinds.get("bottleneck", false)):
		turn.check_focus_alert_id = "bottleneck"
		turn.check_focus_reason = _t("ui.map.cultivation_bottleneck_reached")
		return
	if not at_bn:
		_once_per_bottleneck = false
	# 3) Once-per-lifespan <= 10% warning stop (ADR-0007 Phase C)
	var adv_cfg: Dictionary = gd.file("session_advisor") if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor")) else {}
	var life_sev: String = lifespan_severity_for(float(snap.get("age", 0.0)), float(snap.get("lifespan", 100.0)), adv_cfg)
	if life_sev != "none" and not _once_per_lifespan and not bool(_muted_alert_kinds.get("warning", false)):
		turn.check_focus_alert_id = "lifespan"
		turn.check_focus_reason = _t("ui.map.little_lifespan_left")
		return
	if life_sev == "none":
		_once_per_lifespan = false
	# 4) Active focus risk-band rise vs baseline
	var focus_key: String = _focus_preview_name(turn.focus)
	if focus_key != "":
		var fp_all: Dictionary = GameQuery.focus_previews(session, {"travel_dest_id": turn.destination_id})
		var cur_band: String = str(Dictionary(Dictionary(fp_all.get("focuses", {})).get(focus_key, {})).get("risk_band", ""))
		if cur_band != "":
			var prev_band: String = str(_focus_baselines.get(focus_key, ""))
			if prev_band == "":
				_focus_baselines[focus_key] = cur_band
			elif _risk_band_rank(cur_band) > _risk_band_rank(prev_band):
				turn.check_focus_alert_id = "risk:" + focus_key
				turn.check_focus_reason = _t("ui.map.risk_rose_to", {"p0": focus_key, "p1": cur_band.replace("_", " ")})


static func _focus_preview_name(focus_id: String) -> String:
	match focus_id:
		TurnController.FOCUS_CULTIVATE:
			return "Cultivate"
		TurnController.FOCUS_EXPLORE:
			return "Explore"
		TurnController.FOCUS_MISSION:
			return "Mission"
		TurnController.FOCUS_TRAVEL:
			return "Travel"
		TurnController.FOCUS_CLOSED_DOOR:
			return "ClosedDoor"
		TurnController.FOCUS_RETREAT_UNTIL_RIPE:
			return "RetreatUntilRipe"
	return ""


static func _risk_band_rank(band: String) -> int:
	match band.strip_edges().to_lower():
		"none", "safe":
			return 0
		"low", "mild":
			return 1
		"medium", "contested":
			return 2
		"high", "dangerous":
			return 3
		"can_kill", "deadly":
			return 4
	return 0


func _acknowledge_check_focus() -> void:
	if turn == null:
		return
	var aid: String = turn.check_focus_alert_id
	if aid == "bottleneck":
		_once_per_bottleneck = true
	elif aid == "lifespan":
		_once_per_lifespan = true
	elif aid.begins_with("risk:") and session != null and not _busy():
		var fk: String = aid.substr(5)
		var fp_all: Dictionary = GameQuery.focus_previews(session, {"travel_dest_id": turn.destination_id})
		var cur_band: String = str(Dictionary(Dictionary(fp_all.get("focuses", {})).get(fk, {})).get("risk_band", ""))
		if cur_band != "":
			_focus_baselines[fk] = cur_band
	elif aid != "":
		_ignored_alert_seasons[aid] = 0
	turn.check_focus_reason = ""
	turn.check_focus_alert_id = ""


func _advance_guidance_season_counters() -> void:
	_snoozed_alert_ids.clear()
	var active_ids: Dictionary = {}
	for raw_a in _last_alerts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		if aid == "":
			continue
		active_ids[aid] = true
		if int(a.get("escalate_seasons", 0)) > 0 and str(a.get("group", "")) != "blocking":
			_ignored_alert_seasons[aid] = int(_ignored_alert_seasons.get(aid, 0)) + 1
	for old_id in _ignored_alert_seasons.keys():
		if not active_ids.has(old_id):
			_ignored_alert_seasons.erase(old_id)


func _on_alert_activated(alert: Dictionary) -> void:
	if _busy() or session == null:
		return
	var aid: String = str(alert.get("id", ""))
	if aid != "":
		_ignored_alert_seasons[aid] = 0
	var tw: String = str(alert.get("target_window", "")).strip_edges().to_lower()
	var subj: String = str(alert.get("target_subject", "")).strip_edges()
	match tw:
		"event", "mercy":
			_show_event()
		"perk_pick":
			_open_perk_picker_if_pending(false)
		"way_glimpse":
			_open_way_glimpse_if_pending(false)
		"succession":
			_open_full("succession")
		"tribulation":
			_open_full("tribulation", subj)
		"abode", "field", "alchemy":
			_open_full("abode", subj)
		"dao_do":
			_open_full("dao_do", subj)
		"talismans":
			_open_full("talismans", subj)
		"refining":
			_open_full("refining", subj)
		"auction":
			_open_full("auction", subj)
		"great_project":
			var gp_ev: Dictionary = Dictionary(alert.get("gp_event", {}))
			if gp_ev.is_empty():
				gp_ev = {"place_id": subj}
			jump_to_great_project(gp_ev)
		"character", "inventory", "relationships", "rankings", "sect", "quests", "news", "beasts", "market", "barter", "codex", "wiki", "economy":
			_open_window(tw, "", subj, _end_turn)
		_:
			_open_comparison(turn.focus if turn != null else TurnController.FOCUS_CULTIVATE, turn.destination_id if turn != null else "")


func _on_alert_snoozed(alert_id: String) -> void:
	if alert_id == "":
		return
	_snoozed_alert_ids[alert_id] = true
	if session != null and not _busy():
		_refresh_guidance_hud(StateSnapshot.take(session))


func _on_alert_kind_mute_changed(kind: String, muted: bool) -> void:
	if kind == "":
		return
	_muted_alert_kinds[kind] = muted
	_menu.muted_alert_kinds = _muted_alert_kinds.duplicate(true)
	if session != null and not _busy():
		_refresh_guidance_hud(StateSnapshot.take(session))


func _on_hints_reset_requested() -> void:
	if _settings != null:
		_settings.reset_seen_hints()
	_hint_shown_keys.clear()
	_tooltip_locked_once = false
	if session != null and not _busy():
		_refresh_onboarding_hint()


func _build_hint_ui_context() -> Dictionary:
	var open_scr: String = ""
	if _full.visible and _full.current() != null:
		open_scr = str(_full.current().kind())
	elif _win.visible:
		open_scr = _win.current_kind()
	return {
		"tooltip_open": _tooltip_opened_once and not _tooltip_locked_once,
		"on_map_screen": not _full.visible and not _win.visible and not _fight.visible,
		"focus_taken": _seen_index > 0,
		"open_screen": open_scr,
		"field_or_alchemy_open": open_scr == "abode",
		"foreseen_fight_open": (_centre.visible and _centre.showing_event) or (_fight.visible and _fight.is_fight_prep_open()),
		"market_open": open_scr == "market" or open_scr == "auction",
		"abode_open": open_scr == "abode",
	}


func _refresh_onboarding_hint(is_locale_rebuild: bool = false) -> void:
	var on_sub_tab: bool = _full != null and _full.visible and _full.current() is DaoDoScreen and _dao_do_screen.active_tab() != DaoDoScreen.TAB_DAO_DO
	var wg_open: bool = _way_glimpse_modal != null and _way_glimpse_modal.visible
	if session == null or _busy() or _settings == null or _centre.visible or _comparison.visible or _fight.visible or _tips.is_open() or on_sub_tab or wg_open:
		_hint_banner.clear_hint()
		_layout_bottom_toolbar.call_deferred()
		return
	var meta: Dictionary = GameQuery.playthrough_meta(session)
	var lives_done: int = int(meta.get("lives_completed", 0))
	var max_shows: int = int(_cfg.get("hint_max_shows", 3))
	var active_hints: Array = Advisor.active_onboarding_hints(session, _build_hint_ui_context())
	var chosen: Dictionary = {}
	for raw_h in active_hints:
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var hid: String = str(h.get("id", ""))
		if _settings.should_show_hint(hid, lives_done, true, max_shows):
			chosen = h
			break
	if chosen.is_empty():
		_hint_banner.clear_hint()
	else:
		var hid: String = str(chosen.get("id", ""))
		var season_idx: int = int(GameQuery.clock(session).get("index", 0))
		_settings.increment_hint_shown(hid, season_idx, _screen_open_id, is_locale_rebuild)
		_hint_banner.show_hint(chosen)
	_layout_bottom_toolbar.call_deferred()


func _on_hint_dismissed(hint_id: String) -> void:
	if _settings != null and hint_id != "":
		_settings.dismiss_hint(hint_id)
	_refresh_onboarding_hint()


func _on_tooltip_opened(_source_id: String, _content: Dictionary) -> void:
	if not _tooltip_opened_once:
		_tooltip_opened_once = true
		if session != null and not _busy():
			_refresh_onboarding_hint()


func _on_tooltip_locked(_level_count: int) -> void:
	if not _tooltip_locked_once:
		_tooltip_locked_once = true
		if _settings != null:
			_settings.dismiss_hint("hint_tooltip_pin")
		if session != null and not _busy():
			_refresh_onboarding_hint()


func _evaluate_manual_sow(plot_idx: int, herb_or_item_id: String) -> Dictionary:
	if session == null or _busy():
		return {"ok": false, "downgrade": false, "warning": ""}
	return Advisor.evaluate_manual_sow(session, plot_idx, herb_or_item_id)


func _apply_guidance_event_card(ev: Dictionary, odds: Array) -> void:
	var choices: Array = Array(ev.get("choices", []))
	var has_foreseen_fight: bool = false
	var first_foreseen_idx: int = -1
	for i in choices.size():
		var od: Dictionary = odds[i] as Dictionary if (i < odds.size() and odds[i] is Dictionary) else {}
		if not bool(od.get("has_fight", false)):
			continue
		var fo: Dictionary = Dictionary(od.get("fight_odds", {}))
		if fo.is_empty():
			continue
		var card: Node = _centre.find_child("ChoiceCard_%d" % i, true, false)
		var badge: Control = _centre.find_child("OddsBadge_%d" % i, true, false) as Control
		var mode: String = str(fo.get("mode", "")).strip_edges().to_lower()
		var sit: String = str(fo.get("situation", "")).strip_edges().to_lower()
		var is_qual: bool = (mode == "qualitative_band") or (sit in ["ambush", "blind"]) or (float(fo.get("chance", 0.0)) < 0.0)
		if badge != null:
			badge.visible = false
		if card != null:
			var card_host: Control = card.get_child(0) as Control if (card.get_child_count() > 0 and card.get_child(0) is Control) else (card as Control)
			if card_host != null:
				var old_row: Node = card_host.get_node_or_null("GuidanceBadgeRow_%d" % i)
				if old_row != null:
					card_host.remove_child(old_row)
					old_row.queue_free()
				var brow := HFlowContainer.new()
				brow.name = "GuidanceBadgeRow_%d" % i
				brow.add_theme_constant_override(&"h_separation", 6)
				brow.add_theme_constant_override(&"v_separation", 4)
				card_host.add_child(brow)
				var main_pill := PanelContainer.new()
				main_pill.name = "GuidanceOddsPill_%d" % i
				main_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				var msb := StyleBoxFlat.new()
				msb.set_border_width_all(1)
				msb.set_corner_radius_all(3)
				msb.content_margin_left = 8
				msb.content_margin_right = 8
				msb.content_margin_top = 3
				msb.content_margin_bottom = 3
				var mlbl := Label.new()
				mlbl.name = "GuidanceOddsLabel_%d" % i
				mlbl.add_theme_font_size_override(&"font_size", 12)
				if is_qual:
					# Ambush / Blind: qualitative band ONLY — strictly zero '%' characters!
					var qfmt: Dictionary = HudReadouts.format_qualitative_band(fo)
					msb.bg_color = Color("#241912")
					msb.border_color = Color("#D8A657")
					mlbl.text = str(qfmt.get("pill_text", "◆ Even · Ambush"))
					mlbl.add_theme_color_override(&"font_color", Color("#F4EEDB"))
					TooltipLayer.set_tip(main_pill, {
						"title": _t("ui.fight.encounter_estimate", {"p0": str(qfmt.get("band_display", "◆ Even"))}),
						"fact": _t("ui.map.qualitative_band_only", {"p0": str(qfmt.get("sit_word", "Ambush"))}),
						"summary": _t("ui.map.surprised_encounters_show_a_qualitative_band"),
						"lines": Array(qfmt.get("tooltip_lines", [])),
					})
				else:
					has_foreseen_fight = true
					if first_foreseen_idx < 0:
						first_foreseen_idx = i
					var ffmt: Dictionary = HudReadouts.format_foreseen_odds(fo)
					msb.bg_color = Color("#2A1F12")
					msb.border_color = Color("#E3B860")
					mlbl.text = "%s · %s" % [str(ffmt.get("pill_text", "◆ 50% · Foreseen")), str(ffmt.get("fact_text", ""))]
					mlbl.add_theme_color_override(&"font_color", Color("#F4E5C0"))
					TooltipLayer.set_tip(main_pill, {
						"title": _t("ui.fight.foreseen_fight_odds", {"p0": str(ffmt.get("text", "50%"))}),
						"fact": str(ffmt.get("fact_text", "")),
						"summary": _t("ui.map.simulated_trial_fights_using_your_foreseen_l"),
						"lines": Array(ffmt.get("tooltip_lines", [])),
					})
				main_pill.add_theme_stylebox_override(&"panel", msb)
				main_pill.add_child(mlbl)
				brow.add_child(main_pill)
				if bool(fo.get("alarm_stepped", false)):
					var ab := PanelContainer.new()
					ab.name = "AlarmSteppedBadge_%d" % i
					ab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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
					al.text = _t("ui.fight.alarm_array_stepped_up")
					al.add_theme_font_size_override(&"font_size", 12)
					al.add_theme_color_override(&"font_color", Color("#CFEFE0"))
					ab.add_child(al)
					TooltipLayer.set_tip(ab, {
						"title": _t("ui.fight.alarm_array_step_up"),
						"fact": _t("ui.fight.encounter_readiness_upgraded"),
						"summary": _t("ui.fight.your_alarm_array_warned_you_in_time_stepping"),
					})
					brow.add_child(ab)
				if bool(fo.get("enemy_talisman_caution", false)):
					var wc := PanelContainer.new()
					wc.name = "W6CautionChip_%d" % i
					wc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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
					wl.name = "W6CautionLabel_%d" % i
					wl.text = _t("ui.fight.talisman_caution")
					wl.add_theme_font_size_override(&"font_size", 12)
					wl.add_theme_color_override(&"font_color", Color("#FFE4B5"))
					wc.add_child(wl)
					TooltipLayer.set_tip(wc, {
						"title": _t("ui.fight.combat_talisman_caution"),
						"fact": _t("ui.fight.non_spoiler_warning"),
						"summary": _t("ui.map.this_opponent_may_carry_combat_talismans_or"),
					})
					brow.add_child(wc)
	# Attach temporary Foreseen Prep Override toggle bar for live off-thread recompute
	var old_bar: Node = _centre.find_child("EventPrepOverrideBar", true, false)
	if old_bar != null:
		old_bar.get_parent().remove_child(old_bar)
		old_bar.queue_free()
	if has_foreseen_fight and first_foreseen_idx >= 0:
		var host: Control = _centre.get_node_or_null("VBoxContainer") as Control
		if host == null and _centre.get_child_count() > 0 and _centre.get_child(0) is Control:
			host = _centre.get_child(0) as Control
		if host != null:
			var bar := PanelContainer.new()
			bar.name = "EventPrepOverrideBar"
			bar.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#E8DEC4"), Color("#9E7F45"), 1, 6.0, 2))
			var brow := HBoxContainer.new()
			brow.add_theme_constant_override("separation", 8)
			bar.add_child(brow)
			var bl := Label.new()
			bl.text = _t("ui.map.foreseen_formation_override")
			bl.theme_type_variation = &"RowLabel"
			bl.add_theme_font_size_override("font_size", 12)
			brow.add_child(bl)
			var lay_chk := CheckButton.new()
			lay_chk.name = "EventLayOverrideToggle"
			lay_chk.text = _t("ui.map.lay_diagram_100")
			lay_chk.button_pressed = bool(_event_preview_override.get("lay", true))
			TooltipLayer.set_tip(lay_chk, {
				"title": _t("ui.map.foreseen_lay_override"),
				"summary": _t("ui.map.recalculates_foreseen_trial_fight_odds_off_t"),
			})
			var cidx: int = first_foreseen_idx
			lay_chk.toggled.connect(func(on: bool): _request_event_preview_override(cidx, on))
			brow.add_child(lay_chk)
			var st_lbl := Label.new()
			st_lbl.name = "EventPreviewBusyLabel"
			st_lbl.text = ""
			st_lbl.add_theme_font_size_override("font_size", 11)
			st_lbl.add_theme_color_override("font_color", Color("#6E4600"))
			brow.add_child(st_lbl)
			host.add_child(bar)


func _request_event_preview_override(choice_idx: int, lay_on: bool) -> void:
	if session == null or _busy() or not session.has_pending_event():
		return
	_event_preview_override = {"lay": lay_on}
	_event_preview_choice = choice_idx
	_event_preview_token += 1
	_event_preview_active_token = _event_preview_token
	var st_lbl: Label = _centre.find_child("EventPreviewBusyLabel", true, false) as Label
	if st_lbl != null:
		st_lbl.text = _t("ui.map.updating_odds")
	if _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds({}, true)
	var job_fn: Callable = session.preview_event_choice_job(choice_idx, _event_preview_override)
	_job_kind = "event_preview"
	_job.start(job_fn)


func _on_event_preview_done(out: Dictionary) -> void:
	var st_lbl: Label = _centre.find_child("EventPreviewBusyLabel", true, false) as Label
	if st_lbl != null:
		st_lbl.text = ""
	if _event_preview_active_token != _event_preview_token:
		return
	if _event_preview_choice >= 0 and _event_preview_choice < _current_event_odds.size():
		_current_event_odds[_event_preview_choice] = out.duplicate(true)
		_apply_guidance_event_card(_current_event_view, _current_event_odds)
	if _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds(Dictionary(out.get("fight_odds", out)), false)


func _start_multi_focus() -> void:
	if session == null or _busy() or turn == null:
		return
	var kind: String = "retreat_until_ripe" if turn.focus == TurnController.FOCUS_RETREAT_UNTIL_RIPE else "closed_door"
	var params: Dictionary = {
		"lifespan_warn_acknowledged": _once_per_lifespan,
	}
	if kind == "closed_door":
		params["years"] = turn.closed_door_years
	else:
		params["recipe_id"] = turn.retreat_recipe_id
	_multi_kind = kind
	_multi_digest_lines.clear()
	_tips.close_all()
	_job_kind = "multi_run"
	_job.start(session.run.bind(session.multi_begin.bind(kind, params)))


func _refresh_multi_strip() -> void:
	if not _multi_active or _sealing_strip.visible:
		_multi_strip.visible = false
		return
	_multi_strip.visible = true
	var title_k: String = _t("ui.map.retreat_until_ripe") if _multi_kind == "retreat_until_ripe" else _t("ui.map.closed_door_retreat")
	var status_s: String = (" · " + _t("ui.map.paused", {"p0": _multi_stop_reason})) if _multi_paused else ""
	_multi_label.text = "%s: %d / %d %s%s" % [title_k, _multi_elapsed, maxi(1, _multi_planned), _t("ui.map.seasons"), status_s]
	_multi_bar.min_value = 0.0
	_multi_bar.max_value = float(maxi(1, _multi_planned))
	_multi_bar.value = float(_multi_elapsed)
	_multi_stop_btn.text = _t("ui.map.stop_latched") if _multi_stop_latched else _t("ui.map.stop_esc")
	_multi_stop_btn.disabled = _multi_stop_latched or _multi_paused
	_multi_step_btn.text = _t("ui.map.continue") if _multi_paused else _t("ui.map.advance_season")
	_multi_step_btn.disabled = _busy()


func _latch_multi_stop() -> void:
	if session == null:
		return
	session.multi_latch_stop()
	_multi_stop_latched = true
	_refresh_turn_button()


func _step_or_continue_multi() -> void:
	if session == null or _busy() or not _multi_active:
		return
	_tips.close_all()
	_job_kind = "multi_run"
	if _multi_paused:
		_job.start(session.run.bind(session.multi_continue))
	else:
		_job.start(session.run.bind(session.multi_step.bind({"lifespan_warn_acknowledged": _once_per_lifespan})))


func _end_multi_early() -> void:
	if session == null or _busy() or not _multi_active:
		return
	_tips.close_all()
	_job_kind = "multi_run"
	_job.start(session.run.bind(session.multi_end.bind({"replan_ratings": true})))


func _on_multi_run_done(out: Dictionary) -> void:
	if bool(out.get("lifespan_warn_triggered", false)):
		_once_per_lifespan = true
	if bool(out.get("lifespan_warn_reset", false)):
		_once_per_lifespan = false
	var lines: Array = Array(out.get("lines", []))
	_multi_digest_lines.append_array(lines)
	if not bool(out.get("ok", false)):
		_multi_active = false
		_multi_paused = false
		_multi_stop_latched = false
		_refresh()
		_toast_or_note(str(lines[0]) if not lines.is_empty() else _t("ui.map.seclusion_could_not_continue"))
		return
	_multi_elapsed = int(out.get("elapsed_seasons", _multi_elapsed))
	_multi_planned = maxi(1, int(out.get("planned_seasons", _multi_planned)))
	var done: bool = bool(out.get("done", false))
	var paused: bool = bool(out.get("paused", false))
	_multi_paused = paused
	_multi_stop_reason = str(out.get("stop_reason", ""))
	_multi_stop_latched = bool(out.get("stop_latched", false))
	_multi_active = not done
	_advance_guidance_season_counters()
	_rebuild_places()
	_refresh()
	consume_newly_earned_achievements(out)
	if _needs_succession():
		_multi_active = false
		_open_full("succession")
		return
	if session.has_pending_event() or session.has_pending_mercy():
		_show_event()
		return
	if done:
		var digest_title: String = _t("ui.map.retreat_digest") if _multi_kind == "retreat_until_ripe" else _t("ui.map.seclusion_digest")
		var d_lines: Array = _append_season_achievement_echo(_multi_digest_lines.duplicate())
		_multi_digest_lines.clear()
		_centre_summary(digest_title, d_lines)


## Display-only Side-Trees fixture for `--dao-do-side-trees` and `--dao-do-polish` visual evidence captures (m2-gd-007).
## Reads templates strictly through `DataRegistry`/`GameData` (never mutates session or WorldDB).
func _dao_do_side_trees_fixture() -> Dictionary:
	var make_tree := func(tid: String, kind: String, src_id: String, dname: String, badge: String, tmpl_id: String, ranks: Dictionary) -> Dictionary:
		var tmpl: Dictionary = SideTree.template(gd, tmpl_id)
		var nodes_out: Array = []
		var max_p: int = 0
		var spent: int = 0
		for raw_n in Array(tmpl.get("nodes", [])):
			var nd: Dictionary = (raw_n as Dictionary).duplicate(true)
			var nid: String = str(nd.get("id", ""))
			var mr: int = maxi(1, int(nd.get("max_rank", 1)))
			var rk: int = mini(mr, int(ranks.get(nid, 0)))
			nd["max_rank"] = mr
			nd["rank"] = rk
			var per: Array = []
			var act: Array = []
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", []))
				var suf: String = (" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else ""
				per.append(gd.format_mod(st, val) + suf)
				if rk > 0:
					act.append(gd.format_mod(st, val * float(rk)) + suf)
			nd["mod_lines_per_rank"] = per
			nd["mod_lines_active"] = act
			max_p += mr
			spent += rk
			nodes_out.append(nd)
		return {
			"tree_id": tid,
			"kind": kind,
			"source_id": src_id,
			"name": dname,
			"badge": badge,
			"template_id": tmpl_id,
			"template_title": str(tmpl.get("title", "")),
			"subtitle": str(tmpl.get("subtitle", "")),
			"element": str(tmpl.get("element", "kim")),
			"active": true,
			"inactive_reason": "",
			"ranks": ranks.duplicate(true),
			"points_spent": spent,
			"max_points": max_p,
			"nodes": nodes_out,
		}
	var t_kim: Dictionary = make_tree.call("tech:dia_kim", SideTree.KIND_TECHNIQUE, "dia_kim",
		"Canh Kim Địa Quyết", "Main Technique", "tech_kim", {"root": 1, "edge_1": 1, "focus_1": 1})
	var t_hoa: Dictionary = make_tree.call("tech:dia_hoa", SideTree.KIND_TECHNIQUE, "dia_hoa",
		"Xích Diễm Địa Quyết", "Auxiliary", "tech_hoa", {})
	var t_sword: Dictionary = make_tree.call("item:fix_sword_1", SideTree.KIND_ITEM, "fix_sword_1",
		"Rain-Calling Flying Sword (Hoán Vũ Phi Kiếm)", "Equipped Treasure", "item_blade", {"root": 1})
	return {
		"points": 8,
		"open_dao_marks": 5,
		"side_tree_points_spent": 4,
		"way_points_spent": 0,
		"points_total": 17,
		"next_points": "Next: level 4 +1, Luyện Khí trung kỳ +13, Trúc Cơ breakthrough +31",
		"event_waiting": false,
		"trees": [t_kim, t_hoa, t_sword],
	}


## Display-only The Way (`Đạo`) fixture for `the_way_tab` visual evidence captures (`m3-way-004`, `AC-DAO-15`).
## Reads Way graphs strictly from frozen `gd` (`DaoWay`); never mutates session or WorldDB.
func _the_way_tab_fixture() -> Dictionary:
	var cost_per: int = DaoWay.node_cost(gd)
	var unspent_pts: int = 5
	var kiem_path: PackedInt32Array = DaoWay.shortest_path(gd, "kiem", 0, 155)
	var kiem_open: Array = []
	for nid in kiem_path:
		kiem_open.append(int(nid))
	for extra in [1, 3, 7, 9]:
		if not kiem_open.has(extra):
			kiem_open.append(extra)
	var build_way := func(wid: String, open_ids: Array, forced_state: String) -> Dictionary:
		var w: Dictionary = DaoWay.way(gd, wid)
		if w.is_empty():
			return {}
		var start_id: int = int(w.get("start_id", 0))
		var open_set: Dictionary = {start_id: true}
		for oid in open_ids:
			open_set[int(oid)] = true
		var nodes_out: Array = []
		for raw_n in DaoWay.way_nodes(gd, wid):
			var nd: Dictionary = (raw_n as Dictionary).duplicate(true)
			var nid: int = int(nd.get("id", -1))
			var is_open: bool = open_set.has(nid)
			var is_adj: bool = false
			if not is_open:
				for nb in DaoWay.neighbors(gd, wid, nid):
					if open_set.has(nb):
						is_adj = true
						break
			var is_rival_locked: bool = (wid == "kiem" and nid == 156 and open_set.has(155))
			var mod_lines: Array = []
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", []))
				var suf: String = (" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else ""
				mod_lines.append(gd.format_mod(st, val) + suf)
			nd["open"] = is_open
			nd["cost"] = 0 if (is_open or nid == start_id) else cost_per
			nd["adjacent"] = is_adj
			nd["buyable"] = (not is_open) and is_adj and (not is_rival_locked) and (unspent_pts >= cost_per)
			nd["affordable"] = unspent_pts >= cost_per
			nd["shortfall"] = 0 if is_open else maxi(0, cost_per - unspent_pts)
			nd["rival_locked"] = is_rival_locked
			nd["lock_reason_code"] = "rival_locked" if is_rival_locked else ("already_open" if is_open else "")
			nd["lock_reason"] = "Rival to Nhất Kiếm (One Sword) (Kiếm Đạo)." if is_rival_locked else ""
			nd["shared_minor_duplicate"] = false
			nd["shared_minor_source_way"] = ""
			nd["dead_end"] = false
			nd["mod_lines"] = mod_lines
			nd["marginal_gains"] = []
			nd["cap_warning"] = false
			nd["advisor_warning_id"] = ""
			nd["advisor_text"] = ""
			nodes_out.append(nd)
		var spent_in: int = maxi(0, open_set.size() - 1) * cost_per
		return {
			"id": wid,
			"name": str(w.get("name", wid)),
			"title": str(w.get("title", "")),
			"gloss": str(w.get("gloss", "")),
			"summary": str(w.get("summary", "")),
			"category": str(w.get("category", "")),
			"accent": str(w.get("accent", "#C8D6E5")),
			"start_id": start_id,
			"state": forced_state,
			"points_spent": spent_in,
			"open_nodes": open_set.keys(),
			"facets": Array(w.get("facets", [])).duplicate(true),
			"theme_stats": Array(w.get("theme_stats", [])).duplicate(true),
			"nodes": nodes_out,
			"edges": DaoWay.way_edges(gd, wid).duplicate(true),
		}
	var w_kiem: Dictionary = build_way.call("kiem", kiem_open, "keystoned")
	var w_hoa: Dictionary = build_way.call("hoa", [0], "glimpsed")
	var thoi_all: Array = []
	for nv in DaoWay.way_nodes(gd, "thoi"):
		thoi_all.append(int((nv as Dictionary).get("id", 0)))
	var w_thoi: Dictionary = build_way.call("thoi", thoi_all, "mastered")
	var way_spent_total: int = int(w_kiem.get("points_spent", 0))
	return {
		"points": unspent_pts,
		"open_dao_marks": 12,
		"side_tree_points_spent": 4,
		"way_points_spent": way_spent_total,
		"points_total": unspent_pts + 12 + 4 + way_spent_total,
		"node_cost": cost_per,
		"realm": 1,
		"glimpse_realm_min": 1,
		"can_glimpse": true,
		"way_glimpses_used": {},
		"ways_unlocked": ["kiem", "hoa", "thoi"],
		"next_points": "Next: Trúc Cơ trung kỳ +13, Kết Đan breakthrough +31",
		"event_waiting": false,
		"pending_way_glimpse": {},
		"ways": [w_kiem, w_hoa, w_thoi],
	}


# --- Great Projects (#49) HUD News Banner, Z1a Alerts, Audio & holder_kind Jump Routing -------------------------------

const GP_CHRONICLE_TYPES := [
	"great_project_founded",
	"great_project_stage",
	"great_project_completed",
	"great_project_refined",
	"great_project_setback",
	"great_project_repaired",
	"great_project_decayed",
]


func _build_gp_news_banner() -> void:
	_gp_banner.name = "GreatProjectNewsBanner"
	_gp_banner.anchor_left = 0.0
	_gp_banner.anchor_right = 0.0
	_gp_banner.anchor_top = 1.0
	_gp_banner.anchor_bottom = 1.0
	_gp_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_gp_banner.z_index = 46
	_gp_banner.visible = false
	_gp_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#24150E", 0.96)
	sb.border_color = Color("#C9A25A", 0.98)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.shadow_color = Color(0.03, 0.02, 0.01, 0.58)
	sb.shadow_size = 6
	_gp_banner.add_theme_stylebox_override(&"panel", sb)
	_gp_banner.mouse_entered.connect(func(): _gp_banner_hovered = true)
	_gp_banner.mouse_exited.connect(func(): _gp_banner_hovered = false)

	var row := HBoxContainer.new()
	row.name = "GpBannerRow"
	row.add_theme_constant_override(&"separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_gp_banner.add_child(row)

	_gp_banner_glyph.name = "GpBannerGlyph"
	_gp_banner_glyph.text = "碑"
	_gp_banner_glyph.add_theme_font_size_override(&"font_size", 16)
	_gp_banner_glyph.add_theme_color_override(&"font_color", Color("#F6DC8A"))
	_gp_banner_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gp_banner_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_gp_banner_glyph)

	_gp_banner_label.name = "GpBannerText"
	_gp_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gp_banner_label.max_lines_visible = 2
	_gp_banner_label.custom_minimum_size = Vector2(220.0, 0.0)
	_gp_banner_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gp_banner_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gp_banner_label.add_theme_font_size_override(&"font_size", 13)
	_gp_banner_label.add_theme_color_override(&"font_color", Color("#F4EAD0"))
	# Godot 4.7.1 AccessKit live announcement (never removed DisplayServer.AccessibilityLiveMode).
	_gp_banner_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	_gp_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_gp_banner_label)

	_gp_banner_jump.name = "GpBannerJumpButton"
	_gp_banner_jump.text = _t("ui.hud.gp.jump_works")
	_gp_banner_jump.focus_mode = Control.FOCUS_ALL
	_gp_banner_jump.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gp_banner_jump.custom_minimum_size = Vector2(32, 32)
	_gp_banner_jump.pressed.connect(func():
		var target: Dictionary = _gp_banner_active.duplicate(true)
		_dismiss_gp_banner()
		if not target.is_empty():
			jump_to_great_project(target))
	row.add_child(_gp_banner_jump)

	_gp_banner_close.name = "GpBannerCloseButton"
	_gp_banner_close.text = "×"
	_gp_banner_close.focus_mode = Control.FOCUS_ALL
	_gp_banner_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gp_banner_close.custom_minimum_size = Vector2(32, 32)
	_gp_banner_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_gp_banner_close, _t("ui.common.dismiss"))
	_gp_banner_close.pressed.connect(_dismiss_gp_banner)
	row.add_child(_gp_banner_close)

	add_child(_gp_banner)


## Advances the non-blocking 4.5 s hover-pausable Great Project news banner timer deterministically.
func tick_gp_banner(delta: float) -> void:
	if _gp_banner_active.is_empty():
		if not _gp_banner_queue.is_empty() and not _full.visible and not _fight.visible:
			_show_next_gp_banner()
		return
	if _gp_banner_hovered:
		return
	_gp_banner_elapsed += maxf(0.0, delta)
	var dur: float = float(_cfg.get("gp_banner_seconds", GP_BANNER_SECONDS))
	if _gp_banner_elapsed >= maxf(0.1, dur):
		_dismiss_gp_banner()


## Sets hover-pause state on the Great Project news banner (for deterministic tests).
func set_gp_banner_hovered(hovered: bool) -> void:
	_gp_banner_hovered = hovered


## Returns true while the Great Project news banner is visible on screen.
func gp_banner_visible() -> bool:
	return _gp_banner != null and is_instance_valid(_gp_banner) and _gp_banner.visible


## Returns the Great Project news banner PanelContainer (for tests).
func gp_banner_panel() -> PanelContainer:
	return _gp_banner


## Returns the Great Project news banner Label (carries `AccessibilityServer.LIVE_POLITE`).
func gp_banner_label() -> Label:
	return _gp_banner_label


## Returns the Great Project news banner jump Button.
func gp_banner_jump_button() -> Button:
	return _gp_banner_jump


## Returns recorded Great Project SFX cue IDs triggered since last clear (for tests).
func last_gp_sfx_cues() -> Array[String]:
	return _last_gp_sfx_cues.duplicate()


## Clears recorded Great Project SFX cues.
func clear_last_gp_sfx_cues() -> void:
	_last_gp_sfx_cues.clear()


func _play_gp_sfx(cue_id: String) -> void:
	if cue_id == "":
		return
	_last_gp_sfx_cues.append(cue_id)
	if _audio != null:
		_audio.play_sfx(cue_id)


func _enqueue_gp_banner(ev: Dictionary) -> void:
	_gp_banner_queue.append(ev.duplicate(true))
	if _gp_banner_active.is_empty() and not _full.visible and not _fight.visible:
		_show_next_gp_banner()


func _show_next_gp_banner() -> void:
	if _gp_banner_queue.is_empty():
		_gp_banner_active = {}
		_gp_banner.visible = false
		_layout_bottom_toolbar()
		return
	_gp_banner_active = (_gp_banner_queue.pop_front() as Dictionary).duplicate(true)
	_gp_banner_elapsed = 0.0
	_gp_banner_hovered = false
	_apply_gp_banner_view(_gp_banner_active)
	_gp_banner.visible = not _full.visible and not _fight.visible
	_layout_bottom_toolbar()


func _dismiss_gp_banner() -> void:
	_gp_banner_active = {}
	_gp_banner_elapsed = 0.0
	_gp_banner_hovered = false
	if not _gp_banner_queue.is_empty() and not _full.visible and not _fight.visible:
		_show_next_gp_banner()
	else:
		_gp_banner.visible = false
		_layout_bottom_toolbar()


func _apply_gp_banner_view(ev: Dictionary) -> void:
	var ev_type: String = _gp_event_type(ev)
	var is_setback: bool = ev_type == "great_project_setback" or ev_type == "great_project_decayed"
	var text: String = _loc().render_chronicle(ev)
	var hkind: String = _gp_event_holder_kind(ev)
	var jump_lbl: String = _t("ui.hud.gp.jump_abode") if hkind == "player" else _t("ui.hud.gp.jump_works")
	_gp_banner_glyph.text = "▲" if is_setback else "碑"
	_gp_banner_glyph.add_theme_color_override(&"font_color", Color("#F08A6C") if is_setback else Color("#F6DC8A"))
	_gp_banner_label.text = text
	_gp_banner_jump.text = jump_lbl
	_gp_banner_jump.accessibility_name = "%s — %s" % [jump_lbl, text]
	TooltipLayer.set_tip(_gp_banner_jump, {"id": "gp_banner_jump", "title": jump_lbl, "summary": text})
	TooltipLayer.set_tip(_gp_banner, {"id": "gp_banner_card", "title": text, "summary": jump_lbl})


func _refresh_gp_banner_locale() -> void:
	if not _gp_banner_active.is_empty():
		_apply_gp_banner_view(_gp_banner_active)
		_layout_bottom_toolbar()
	_gp_banner_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_gp_banner_close, _t("ui.common.dismiss"))


func _snapshot_gp_overlay_state(items: Array) -> void:
	_gp_prev_by_place.clear()
	for raw in items:
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			var pid: String = str(d.get("place_id", ""))
			if pid != "":
				_gp_prev_by_place[pid] = d.duplicate(true)


func _process_season_great_project_events(result: Dictionary) -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	# 1) Explicit Great Project events inside result.events
	for raw_ev in Array(result.get("events", [])):
		if raw_ev is Dictionary:
			var ev: Dictionary = raw_ev as Dictionary
			if _gp_event_type(ev) != "":
				var ek: String = _gp_event_dedup_key(ev)
				if not seen_keys.has(ek):
					seen_keys[ek] = true
					collected.append(ev.duplicate(true))
	# 2) New Chronicle / News Great Project events from GameQuery.event_news(session)
	if session != null and not _busy():
		var ev_news: Dictionary = GameQuery.event_news(session, 50)
		for raw_n in Array(ev_news.get("news", [])):
			if not (raw_n is Dictionary):
				continue
			var n_ev: Dictionary = raw_n as Dictionary
			if _gp_event_type(n_ev) == "":
				continue
			var eid: String = str(n_ev.get("id", ""))
			if eid != "" and _gp_seen_event_ids.has(eid):
				continue
			if eid != "":
				_gp_seen_event_ids[eid] = true
			var ek: String = _gp_event_dedup_key(n_ev)
			if not seen_keys.has(ek):
				seen_keys[ek] = true
				collected.append(n_ev.duplicate(true))
		# 3) Diff pure-peek map_great_projects snapshot for transitions not surfaced in event_news
		var cur_list: Array = GameQuery.map_great_projects(session)
		for raw_cur in cur_list:
			if not (raw_cur is Dictionary):
				continue
			var cur: Dictionary = raw_cur as Dictionary
			var pid: String = str(cur.get("place_id", ""))
			if pid == "" or not _gp_prev_by_place.has(pid):
				continue
			var prev: Dictionary = _gp_prev_by_place[pid] as Dictionary
			var ev_synthesized: Dictionary = _synthesize_gp_transition_event(prev, cur)
			if not ev_synthesized.is_empty():
				var ek: String = _gp_event_dedup_key(ev_synthesized)
				if not seen_keys.has(ek):
					seen_keys[ek] = true
					collected.append(ev_synthesized)
		_snapshot_gp_overlay_state(cur_list)
	return ingest_great_project_events(collected)


## Ingests structured `history.great_project_*` Chronicle events: renders localized copy via `loc.render_chronicle`,
## raises non-blocking Z1a alerts + 4.5 s hover-pausable news banner + `AccessibilityServer.LIVE_POLITE` announcements
## for `great_project_completed` and player-Patron/owner `great_project_setback`, and fires audio hooks.
func ingest_great_project_events(events: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sidx: int = int(GameQuery.clock(session).get("index", 0)) if (session != null and not _busy()) else 0
	var alerts_added: bool = false
	for raw_ev in events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = _normalize_gp_event(raw_ev as Dictionary)
		var ev_type: String = _gp_event_type(ev)
		if ev_type == "":
			continue
		out.append(ev)
		var rendered: String = _loc().render_chronicle(ev)
		var params: Dictionary = Dictionary(ev.get("text_params", {}))
		var pid: String = str(params.get("place_id", ev.get("place_id", "")))
		var hkind: String = _gp_event_holder_kind(ev)
		var is_patron: bool = bool(params.get("is_patron", false))
		var kind: String = str(params.get("kind", ""))
		var place_name: String = str(params.get("place_name", pid))
		var proj_display: String = _gp_kind_display(kind, str(params.get("project_name", "")))
		if ev_type in ["great_project_completed", "great_project_stage", "great_project_refined", "great_project_repaired"]:
			_play_gp_sfx("sfx_gp_stage_complete")
		elif ev_type in ["great_project_setback", "great_project_decayed"]:
			_play_gp_sfx("sfx_gp_setback")
		var notify_major: bool = (ev_type == "great_project_completed") \
			or (ev_type == "great_project_setback" and (is_patron or hkind == "player"))
		if notify_major:
			var is_completed: bool = ev_type == "great_project_completed"
			var alert_id: String = "gp:%s:%s:%d" % [ev_type, pid, sidx]
			_upsert_gp_alert({
				"id": alert_id,
				"group": "opportunity" if is_completed else "warning",
				"kind": "great_project",
				"severity": "goal" if is_completed else "warn",
				"icon_key": "dao" if is_completed else "health",
				"snoozable": true,
				"escalate_seasons": 0,
				"title_key": "ui.hud.gp.alert_completed" if is_completed else "ui.hud.gp.alert_setback",
				"params": {"project": proj_display, "place": place_name, "kind": kind},
				"text": rendered,
				"summary": rendered,
				"target_window": "great_project",
				"target_subject": pid,
				"gp_event": ev.duplicate(true),
			})
			alerts_added = true
			_enqueue_gp_banner(ev)
			_announce_polite(rendered)
	if alerts_added and session != null and not _busy() and not GameQuery.player(session).is_empty():
		_refresh_guidance_hud(StateSnapshot.take(session))
	return out


func _upsert_gp_alert(alert: Dictionary) -> void:
	var aid: String = str(alert.get("id", ""))
	for i in _gp_session_alerts.size():
		if str((_gp_session_alerts[i] as Dictionary).get("id", "")) == aid:
			_gp_session_alerts[i] = alert
			return
	_gp_session_alerts.append(alert)


func _refresh_gp_alerts_locale() -> void:
	for i in _gp_session_alerts.size():
		var al: Dictionary = _gp_session_alerts[i] as Dictionary
		var ev: Dictionary = Dictionary(al.get("gp_event", {}))
		if ev.is_empty():
			continue
		var rendered: String = _loc().render_chronicle(ev)
		var params: Dictionary = Dictionary(ev.get("text_params", {}))
		var kind: String = str(params.get("kind", ""))
		var proj_display: String = _gp_kind_display(kind, str(params.get("project_name", "")))
		var place_name: String = str(params.get("place_name", ""))
		al["params"] = {"project": proj_display, "place": place_name, "kind": kind}
		al["text"] = rendered
		al["summary"] = rendered
		_gp_session_alerts[i] = al


func _gp_kind_display(kind: String, fallback: String) -> String:
	if kind == "":
		return fallback
	var key: String = "gp.kind." + kind + ".name"
	var translated: String = _t(key)
	return translated if translated != key else fallback


static func _gp_event_type(ev: Dictionary) -> String:
	var raw: String = str(ev.get("type", ev.get("kind", ""))).strip_edges()
	if raw in GP_CHRONICLE_TYPES:
		return raw
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var tk: String = str(ev.get("text_key", data.get("text_key", ""))).strip_edges()
	if tk.begins_with("history."):
		var suffix: String = tk.substr(8)
		if suffix in GP_CHRONICLE_TYPES:
			return suffix
	return ""


static func _gp_event_holder_kind(ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(ev.get("text_params", data.get("text_params", {})))
	var hk: String = str(ev.get("holder_kind", data.get("holder_kind", params.get("holder_kind", "")))).strip_edges()
	return hk


static func _gp_event_dedup_key(ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(ev.get("text_params", data.get("text_params", {})))
	return "%s|%s|%d|%d" % [
		_gp_event_type(ev),
		str(params.get("place_id", ev.get("place_id", data.get("place_id", "")))),
		int(params.get("stage", 0)),
		int(params.get("refinement", 0)),
	]


static func _normalize_gp_event(ev: Dictionary) -> Dictionary:
	var out: Dictionary = ev.duplicate(true)
	var ev_type: String = _gp_event_type(out)
	if ev_type == "":
		return out
	var data: Dictionary = Dictionary(out.get("data", {})) if out.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(out.get("text_params", data.get("text_params", {}))).duplicate(true)
	if not params.has("place_id"):
		params["place_id"] = str(out.get("place_id", data.get("place_id", "")))
	if not params.has("province_id"):
		params["province_id"] = str(out.get("province_id", data.get("province_id", "")))
	if not params.has("kind"):
		params["kind"] = str(out.get("kind", data.get("kind", "")))
	if not params.has("holder_kind"):
		params["holder_kind"] = _gp_event_holder_kind(out)
	out["type"] = ev_type
	out["text_key"] = "history." + ev_type
	out["text_params"] = params
	data["text_key"] = "history." + ev_type
	data["text_params"] = params.duplicate(true)
	data["place_id"] = str(params.get("place_id", ""))
	data["province_id"] = str(params.get("province_id", ""))
	data["holder_kind"] = str(params.get("holder_kind", ""))
	out["data"] = data
	return out


static func _synthesize_gp_transition_event(prev: Dictionary, cur: Dictionary) -> Dictionary:
	var p_stage: int = int(prev.get("stage", 0))
	var c_stage: int = int(cur.get("stage", 0))
	var p_ref: int = int(prev.get("refinement", 0))
	var c_ref: int = int(cur.get("refinement", 0))
	var p_ss: String = str(prev.get("standing_state", "unbuilt"))
	var c_ss: String = str(cur.get("standing_state", "unbuilt"))
	var max_s: int = int(cur.get("max_stages", 0))
	var ev_type: String = ""
	if c_stage > p_stage:
		ev_type = "great_project_completed" if (max_s > 0 and c_stage >= max_s and c_ss == "intact") else "great_project_stage"
	elif c_ref > p_ref:
		ev_type = "great_project_refined"
	elif p_ss != "damaged" and c_ss == "damaged":
		ev_type = "great_project_setback"
	elif p_ss == "damaged" and c_ss == "intact":
		ev_type = "great_project_repaired"
	elif c_stage < p_stage or c_ref < p_ref:
		ev_type = "great_project_decayed"
	if ev_type == "":
		return {}
	var params := {
		"place_id": str(cur.get("place_id", "")),
		"place_name": str(cur.get("place_name", "")),
		"province_id": str(cur.get("province_id", "")),
		"continent_id": int(cur.get("continent_id", -1)),
		"kind": str(cur.get("kind", "")),
		"project_name": str(cur.get("name", "")),
		"holder_id": str(cur.get("holder_id", "")),
		"holder_kind": str(cur.get("holder_kind", "")),
		"holder_name": str(cur.get("holder_name", "")),
		"stage": c_stage,
		"max_stages": max_s,
		"refinement": c_ref,
		"is_patron": bool(cur.get("is_patron", false)),
	}
	return _normalize_gp_event({"type": ev_type, "text_key": "history." + ev_type, "text_params": params})


## Unified `holder_kind`-aware Great Project jump router (`UX B2`, `B4`, `AC-HUD-GP-05`):
## - `holder_kind == "player"` -> opens `AbodeScreen` scrolled to `Monument` (`jump_to("monument")`).
## - Else -> glides camera to `place_id` at `region_zoom_px` (1-frame snap under Reduced Motion) and opens
##   `ProvinceWindow` scrolled to `P3 Works` focusing `place_id`.
func jump_to_great_project(payload: Dictionary) -> String:
	if _busy() or session == null:
		return ""
	var data: Dictionary = Dictionary(payload.get("data", {})) if payload.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(payload.get("text_params", data.get("text_params", {})))
	var pid: String = str(payload.get("place_id", params.get("place_id", data.get("place_id", "")))).strip_edges()
	var hkind: String = str(payload.get("holder_kind", params.get("holder_kind", data.get("holder_kind", "")))).strip_edges()
	var prov_raw: Variant = payload.get("province_id", params.get("province_id", data.get("province_id", "")))
	if (hkind == "" or str(prov_raw) == "") and pid != "":
		var gp_cached: Dictionary = _map.great_project_for_place(pid)
		if not gp_cached.is_empty():
			if hkind == "":
				hkind = str(gp_cached.get("holder_kind", ""))
			if str(prov_raw) == "":
				prov_raw = gp_cached.get("province_id", "")
	if hkind == "player":
		_centre.hide_window()
		turn.window_open = false
		_jump_to_abode_monument()
		return "abode"
	var prov_num: int = _parse_province_num(prov_raw)
	if prov_num <= 0 and pid != "":
		var p_info: Dictionary = GameQuery.place(session, pid)
		prov_num = _parse_province_num(p_info.get("province_id", ""))
		if prov_num <= 0 and p_info.has("tile"):
			var p_tile := Vector2i(int(p_info.tile[0]), int(p_info.tile[1]))
			prov_num = _map.province_at(_map.tile_to_local(p_tile))
	if _full.visible:
		_close_full()
	_centre.hide_window()
	turn.window_open = false
	_places.close_panel()
	_panel.close_panel()
	if pid != "":
		_map.jump_to_place(pid)
	if prov_num > 0:
		_open_window("provinces", str(prov_num), "works", _map)
		if _province != null and is_instance_valid(_province):
			if _province.has_method("scroll_to_works"):
				_province.call("scroll_to_works", pid)
				_province.call_deferred("scroll_to_works", pid)
			elif _province.has_method("jump_to"):
				_province.call("jump_to", "works")
				_province.call_deferred("jump_to", "works")
		return "province"
	return ""


static func _parse_province_num(raw: Variant) -> int:
	if raw is int:
		return int(raw)
	if raw is float:
		return int(raw)
	var s: String = str(raw).strip_edges()
	if s.begins_with("v") or s.begins_with("V"):
		s = s.substr(1)
	return s.to_int() if s.is_valid_int() else 0


func _jump_to_abode_monument() -> void:
	_open_full("abode", "", "monument")


func _on_great_project_camera_jump(place_id: String) -> void:
	if place_id != "" and _map != null:
		_map.jump_to_place(place_id)


func _on_great_project_emblem_clicked(place_id: String, gp: Dictionary) -> void:
	var payload: Dictionary = gp.duplicate(true)
	if str(payload.get("place_id", "")) == "":
		payload["place_id"] = place_id
	jump_to_great_project(payload)


func _on_map_tooltip_requested(source: Control) -> void:
	if _tips == null or source == null or not is_instance_valid(source) or _busy():
		return
	var tip_content: Dictionary = _tips._content_of(source, Vector2.INF)
	if tip_content.is_empty():
		return
	_tips.chain.open_keyboard(_tips._source_id(source, tip_content), tip_content)
	_tips._root_source = source
	_tips._sync()
	_tips._place_all()


func _attach_summary_gp_links(events: Array) -> void:
	if events.is_empty() or _centre == null or not is_instance_valid(_centre):
		return
	var eff_box: VBoxContainer = _centre.find_child("EffectLines", true, false) as VBoxContainer
	if eff_box == null:
		return
	for c in eff_box.get_children():
		if str(c.name).begins_with("GpSummaryLinkRow_"):
			eff_box.remove_child(c)
			c.queue_free()
	var added: int = 0
	for i in events.size():
		if not (events[i] is Dictionary):
			continue
		var ev: Dictionary = events[i] as Dictionary
		var hkind: String = _gp_event_holder_kind(ev)
		var jump_txt: String = _t("ui.hud.gp.jump_abode") if hkind == "player" else _t("ui.hud.gp.jump_works")
		var row := HBoxContainer.new()
		row.name = "GpSummaryLinkRow_%d" % i
		row.add_theme_constant_override(&"separation", 8)
		var btn := LinkButton.new()
		btn.name = "GpSummaryJump_%d" % i
		btn.text = "%s — %s" % [jump_txt, _loc().render_chronicle(ev)]
		btn.focus_mode = Control.FOCUS_ALL
		var ev_copy: Dictionary = ev.duplicate(true)
		TooltipLayer.set_tip(btn, {"id": "summary_gp:%d" % i, "title": jump_txt, "summary": _loc().render_chronicle(ev_copy)})
		btn.pressed.connect(func(): jump_to_great_project(ev_copy))
		row.add_child(btn)
		eff_box.add_child(row)
		added += 1
	if added > 0:
		eff_box.visible = true


func _attach_news_gp_links() -> void:
	if session == null or _busy() or not _win.visible or _win.current_kind() != "news":
		return
	var nw: Control = _win.current()
	if nw == null or not is_instance_valid(nw):
		return
	var ev_news: Dictionary = GameQuery.event_news(session, 50)
	for raw_n in Array(ev_news.get("news", [])):
		if not (raw_n is Dictionary):
			continue
		var ev: Dictionary = raw_n as Dictionary
		if _gp_event_type(ev) == "":
			continue
		var eid: String = str(ev.get("id", ""))
		if eid == "":
			continue
		var card: Control = nw.find_child("News_" + eid, true, false) as Control
		if card == null or card.get_child_count() == 0:
			continue
		var col: VBoxContainer = card.get_child(0) as VBoxContainer
		if col == null:
			continue
		var old_btn: Node = col.get_node_or_null("GpChronicleJump")
		if old_btn != null:
			col.remove_child(old_btn)
			old_btn.queue_free()
		var hkind: String = _gp_event_holder_kind(ev)
		var jump_txt: String = _t("ui.hud.gp.jump_abode") if hkind == "player" else _t("ui.hud.gp.jump_works")
		var lb := LinkButton.new()
		lb.name = "GpChronicleJump"
		lb.text = jump_txt + " ›"
		lb.focus_mode = Control.FOCUS_ALL
		var ev_copy: Dictionary = _normalize_gp_event(ev)
		TooltipLayer.set_tip(lb, {"id": "news_gp:" + eid, "title": jump_txt, "summary": _loc().render_chronicle(ev_copy)})
		lb.pressed.connect(func(): jump_to_great_project(ev_copy))
		col.add_child(lb)


## Display-only screenshot fixture for `great-projects-map-far-*.png` (AC-HUD-GP-01, 02, 05, 06).
func _setup_gp_map_far_fixture() -> void:
	_apply_accessibility(true, false)
	_hint_banner.clear_hint()
	_toast_stack.clear_all()
	_map.zoom_fit()
	var items: Array = GameQuery.map_great_projects(session)
	var found_39: Dictionary = {}
	for i in items.size():
		var gp: Dictionary = items[i] as Dictionary
		if int(gp.get("continent_id", -1)) == 39:
			gp["stage"] = 5
			gp["max_stages"] = 5
			gp["effective_stage"] = 5
			gp["refinement"] = 2
			gp["standing_state"] = "intact"
			gp["far_map_emblem_active"] = true
			gp["show_far_emblem"] = true
			gp["is_patron"] = true
			gp["stage_sprite_key"] = "tu_linh_dai_tran_39_5.png"
			gp["has_custom_stage_art"] = true
			found_39 = gp.duplicate(true)
			items[i] = gp
			break
	_map.set_great_projects(items)
	if not found_39.is_empty():
		var ev_fx := {
			"type": "great_project_completed",
			"text_key": "history.great_project_completed",
			"text_params": {
				"place_id": str(found_39.get("place_id", "")),
				"place_name": str(found_39.get("place_name", "Tử Điện Thành")),
				"province_id": str(found_39.get("province_id", "")),
				"kind": "tu_linh_dai_tran",
				"project_name": _t("gp.kind.tu_linh_dai_tran.name"),
				"holder_kind": "sect",
				"stage": 5,
				"max_stages": 5,
				"refinement": 2,
				"is_patron": true,
			},
		}
		_gp_banner_queue.clear()
		_gp_banner_active = {}
		ingest_great_project_events([ev_fx])
		_hint_banner.clear_hint()
		_layout_bottom_toolbar()
		var emb_ctl: Control = _map.far_emblem_control(str(found_39.get("place_id", "")))
		if emb_ctl != null and emb_ctl.visible:
			_on_map_tooltip_requested(emb_ctl)


## Display-only screenshot fixture for `great-projects-map-near-*.png` (AC-HUD-GP-03, 04, 06).
## Frames Year-0 landmarks `12` (Thải Chi Cốc, `dan_lo_12_2.png`) and `47` (Đào Sa Thị, `thuong_hoi_quan_47_3.png`)
## alongside a nearby non-example place showing its base miniature + `Stage 2/3` fallback pill + non-colour state pills.
func _setup_gp_map_near_fixture() -> void:
	_apply_accessibility(true, false)
	_hint_banner.clear_hint()
	_toast_stack.clear_all()
	_tips.close_all()
	_gp_banner.visible = false
	_gp_banner_active = {}
	_gp_banner_queue.clear()
	var items: Array = GameQuery.map_great_projects(session)
	var gp_pids: Dictionary = {}
	for i in items.size():
		var gp: Dictionary = items[i] as Dictionary
		var cid: int = int(gp.get("continent_id", -1))
		gp_pids[str(gp.get("place_id", ""))] = true
		if cid == 12:
			gp["stage"] = 2
			gp["max_stages"] = 3
			gp["standing_state"] = "intact"
			gp["work_phase"] = "building"
			gp["work_mode"] = "stage"
			gp["seasons_left"] = 3
			gp["stage_sprite_key"] = "dan_lo_12_2.png"
			gp["has_custom_stage_art"] = true
			items[i] = gp
		elif cid == 47:
			gp["stage"] = 3
			gp["max_stages"] = 4
			gp["standing_state"] = "unpaid"
			gp["unpaid_seasons"] = 2
			gp["work_phase"] = "idle"
			gp["stage_sprite_key"] = "thuong_hoi_quan_47_3.png"
			gp["has_custom_stage_art"] = true
			items[i] = gp
	# Find two nearby known non-example places around [250, 72] for non-example Stage 2/3 fallback pill & damaged glyph.
	var near_candidates: Array = []
	for p in _known_cache:
		var pid: String = str(p.get("id", ""))
		if gp_pids.has(pid) or not p.has("tile"):
			continue
		var pt := Vector2(int(p.tile[0]), int(p.tile[1]))
		var dist: float = pt.distance_to(Vector2(250.0, 72.0))
		if dist >= 6.0 and dist <= 34.0:
			near_candidates.append({"p": p, "d": dist})
	near_candidates.sort_custom(func(a, b): return float(a.d) < float(b.d))
	if near_candidates.size() >= 1:
		var p1: Dictionary = near_candidates[0].p
		items.append({
			"place_id": str(p1.id),
			"continent_id": int(p1.get("continent_id", -1)),
			"province_id": str(p1.get("province_id", "")),
			"place_name": str(p1.get("name", p1.id)),
			"kind": "linh_dien",
			"name": _t("gp.kind.linh_dien.name"),
			"name_key": "gp.kind.linh_dien.name",
			"name_han": _t("gp.kind.linh_dien.name_han"),
			"name_han_key": "gp.kind.linh_dien.name_han",
			"stage": 2,
			"max_stages": 3,
			"refinement": 0,
			"effective_stage": 2,
			"standing_state": "intact",
			"work_phase": "idle",
			"work_mode": "none",
			"seasons_left": 0,
			"unpaid_seasons": 0,
			"holder_id": "",
			"holder_kind": "sect",
			"holder_name": str(p1.get("holder_name", "")),
			"is_patron": false,
			"stage_sprite_key": "",
			"has_custom_stage_art": false,
			"far_map_emblem_active": false,
			"show_far_emblem": false,
			"perk_name": "gp.kind.linh_dien.perk_name",
			"perk_desc": "gp.kind.linh_dien.perk_desc",
			"tile": Array(p1.get("tile", [])).duplicate(),
			"size_tiles": 0.0,
		})
	if near_candidates.size() >= 2:
		var p2: Dictionary = near_candidates[1].p
		items.append({
			"place_id": str(p2.id),
			"continent_id": int(p2.get("continent_id", -1)),
			"province_id": str(p2.get("province_id", "")),
			"place_name": str(p2.get("name", p2.id)),
			"kind": "ho_thanh_dai_tran",
			"name": _t("gp.kind.ho_thanh_dai_tran.name"),
			"name_key": "gp.kind.ho_thanh_dai_tran.name",
			"name_han": _t("gp.kind.ho_thanh_dai_tran.name_han"),
			"name_han_key": "gp.kind.ho_thanh_dai_tran.name_han",
			"stage": 2,
			"max_stages": 4,
			"refinement": 0,
			"effective_stage": 1,
			"standing_state": "damaged",
			"work_phase": "idle",
			"work_mode": "none",
			"seasons_left": 0,
			"unpaid_seasons": 0,
			"holder_id": "",
			"holder_kind": "sect",
			"holder_name": str(p2.get("holder_name", "")),
			"is_patron": false,
			"stage_sprite_key": "",
			"has_custom_stage_art": false,
			"far_map_emblem_active": false,
			"show_far_emblem": false,
			"perk_name": "gp.kind.ho_thanh_dai_tran.perk_name",
			"perk_desc": "gp.kind.ho_thanh_dai_tran.perk_desc",
			"tile": Array(p2.get("tile", [])).duplicate(),
			"size_tiles": 0.0,
		})
	_map.set_region_zoom(true, Vector2(250.0, 74.0))
	_map.zoom_by(12.0 / _map.tile_scale())
	_map.set_great_projects(items)
	_hint_banner.clear_hint()
	_layout_bottom_toolbar()


## Display-only screenshot fixture for `great-projects-province-*.png`: EU4 side-by-side Works Wing open
## inside WindowHost with stage-reactive banner `tu_linh_dai_tran_s4.png`, circular medallions, right-edge actions,
## 4-column painted Buildings icon grid (built + open `+` + locked slots), and 2×3 Province Values strip.
func _setup_gp_province_fixture() -> void:
	_apply_accessibility(true, false)
	_hint_banner.clear_hint()
	_toast_stack.clear_all()
	_tips.close_all()
	_gp_banner.visible = false
	_gp_banner_active = {}
	_gp_banner_queue.clear()
	_map.zoom_fit()
	_sync_compact_windows(false)
	var prov_num: int = 89
	for p_v in GameQuery.known_places(session):
		if p_v is Dictionary and int((p_v as Dictionary).get("continent_id", -1)) == 39:
			var vid39: String = str((p_v as Dictionary).get("province_id", ""))
			if vid39.begins_with("v") and vid39.substr(1).is_valid_int():
				prov_num = int(vid39.substr(1))
			break
	var live_pv: Dictionary = GameQuery.province(session, prov_num)
	var pv: Dictionary = live_pv.duplicate(true) if not live_pv.is_empty() else {}
	pv["id"] = prov_num
	pv["key"] = str(pv.get("key", "prov_p39"))
	pv["kind"] = "settlement"
	pv["seat_kind"] = "city"
	pv["name"] = str(pv.get("name", "Tử Điện"))
	pv["name_han"] = str(pv.get("name_han", "紫電"))
	pv["gloss"] = str(pv.get("gloss", "Purple Lightning"))
	pv["region_name"] = str(pv.get("region_name", "Tĩnh Lưu"))
	pv["holder_name"] = str(pv.get("holder_name", "Lạc Hà Tông"))
	if str(pv.get("lore", "")) == "":
		pv["lore"] = "Thunder-lit plateau city crowned by an ancient gathering formation."
	pv["art_order"] = [39]
	var st: Dictionary = Dictionary(pv.get("stats", {})).duplicate(true)
	st["population"] = 14.2
	st["capacity"] = 18.0
	st["main_good"] = str(st.get("main_good", "herb2"))
	st["secondary_goods"] = Array(st.get("secondary_goods", ["ore2"]))
	st["buildings"] = [
		{"kind": "road", "name": "Road", "level": 3, "state": "active"},
		{"kind": "road", "name": "Road", "level": 3, "state": "active"},
		{"kind": "market_hall", "name": "Market hall", "level": 2, "state": "active"},
		{"kind": "granary", "name": "Granary", "level": 2, "state": "active"},
		{"kind": "alchemy_hall", "name": "Alchemy hall", "level": 2, "state": "active"},
		{"kind": "talisman_hall", "name": "Talisman hall", "level": 1, "state": "active"},
	]
	st["slots"] = 7
	st["infrastructure"] = 880
	st["infra_old"] = 120
	st["usage"] = 720
	st["access"] = 0.92
	st["development"] = 19
	st["density"] = 1.84
	st["states"] = ["normal"]
	pv["stats"] = st
	pv["orders"] = [
		{"kind": "market_hall", "name": "Market hall", "level": 3, "cost": 800, "repair": false, "affordable": true},
	]
	var pid39: String = str(Dictionary(pv.get("place_ids", {})).get("39", "pl_39"))
	var rec39 := {
		"place_id": pid39, "continent_id": 39, "place_name": "Tử Điện Thành", "place_name_key": "place.39",
		"province_id": "v39", "kind": "tu_linh_dai_tran",
		"name": "Great Gathering Array", "name_key": "gp.kind.tu_linh_dai_tran.name",
		"name_han": "Tụ Linh Đại Trận", "name_han_key": "gp.kind.tu_linh_dai_tran.name_han",
		"maintenance": "upkept", "candidate_kinds": [],
		"holder_id": "sect_lac_ha", "holder_kind": "sect", "holder_name": str(pv.get("holder_name", "Lạc Hà Tông")),
		"holder_label_key": "ui.abode.monument.holder_sect_seat",
		"is_own_sect_holder": true, "province_project_busy": false,
		"stage": 4, "max_stages": 5, "refinement": 0, "effective_stage": 4,
		"standing_state": "intact", "unpaid_seasons": 0, "ruin_seasons": 4, "damaged_stage": 0,
		"work_phase": "funding", "work_mode": "stage", "seasons_left": 6, "work_paused_unpaid": false,
		"target_cost": 72600, "pool_lt": 28500, "rem_lt": 44100, "npc_alloc": 2611, "est_seasons_left": 17,
		"player_pledged_total": 4500, "player_pledged_stage": 4500, "is_patron": false,
		"patron_needed_lt": 10000, "patron_lt_abs": 10000, "patron_threshold_frac": 0.25,
		"min_pledge": 100, "max_pledge": 15000, "player_linh_thach": 15000, "player_st": 20.0,
		"gp_cp_per_lt": 0.5, "gp_st_lt_unit": 1000, "gp_st_cap_season": 10, "gp_st_raw_used": 0,
		"look_only_locked": false, "can_pledge": true, "pledge_refusal_reason": "",
		"can_start_work": false, "start_work_modes": [], "next_work": null, "start_work_refusal_reason": "",
		"lever_breakdowns": [
			{"label_key": "gp.lever.density_d2u", "value_text": "+0.48",
				"breakdown": {"total": 0.48, "steps": [
					{"op": "=", "label": "Base per stage", "value": 0.12, "after": 0.12},
					{"op": "x", "label": "Stage 4", "value": 4.0, "after": 0.48},
				]}},
		],
		"perk_unlocked": false, "perk_status": "locked",
		"perk_name": "gp.kind.tu_linh_dai_tran.perk_name", "perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
		"perk_access_class": "active",
		"perk_breakdown": {"total": 2.10, "steps": [{"op": "=", "label": "Cap lift target", "value": 2.10, "after": 2.10}]},
		"upkeep_season": 1402, "upkeep_cash": 701, "upkeep_kind": 701,
		"upkeep_breakdown": {"total": 1402.0, "steps": [
			{"op": "=", "label": "Base cost", "value": 280400.0, "after": 280400.0},
			{"op": "x", "label": "Upkeep 0.5%", "value": 0.005, "after": 1402.0},
		]},
		"setback_breakdown": {"total": 0.0, "steps": []},
		"stage_sprite_key": "tu_linh_dai_tran_39_4.png", "has_custom_stage_art": true, "far_map_emblem_active": false,
	}
	pv["great_projects"] = [rec39]
	pv["great_project_access"] = {
		pid39: {
			"has_active_perk": true, "place_id": pid39, "kind": "tu_linh_dai_tran",
			"perk_name": "gp.kind.tu_linh_dai_tran.perk_name", "perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
			"perk_cadence": "yearly_array", "standing_state": "intact", "perk_active": true,
			"access_status": "free_member", "access_fee": 0, "holder_name": str(pv.get("holder_name", "Lạc Hà Tông")),
			"fee_breakdown": {"total": 0.0, "steps": []},
			"perk_breakdown": {"total": 0.714, "steps": [{"op": "=", "label": "Upkeep mult", "value": 0.714, "after": 0.714}]},
			"pass_enabled": true, "auto_paused": false, "auto_pause_reason": "",
			"can_toggle": true, "toggle_refusal_reason": "",
		},
	}
	_win.open_view("provinces", pv, "overview", _end_turn)
	if _province != null:
		_province.set_works_wing_open(true)
	_win.sync_width()
	_hint_banner.clear_hint()
	_layout_bottom_toolbar()


## Display-only screenshot fixture for `great-projects-abode-*.png`: AbodeScreen showing the MONUMENT panel
## with stage-reactive panoramic banner `dan_lo_s2.png`, circular medallions, Grade-Drop Parity, and Tu Linh Tran upkeep cut.
func _setup_gp_abode_fixture() -> void:
	_apply_accessibility(true, false)
	_hint_banner.clear_hint()
	_toast_stack.clear_all()
	_tips.close_all()
	_gp_banner.visible = false
	_gp_banner_active = {}
	_gp_banner_queue.clear()
	var v_ab: Dictionary = AbodeScreen.sample_view()
	v_ab["grade"] = 3
	v_ab["slots"] = 3
	v_ab["used"] = 3
	var works_arr: Array = Array(v_ab.get("works", [])).duplicate(true)
	if works_arr.size() >= 2 and works_arr[1] is Dictionary:
		var w1: Dictionary = works_arr[1] as Dictionary
		w1["gp_upkeep_cut"] = {
			"active": true, "multiplier": 0.714, "refinement": 1, "access_kind": "outsider_pass",
			"access_status": "outsider_fee", "access_fee": 675, "toggle_eligible": true, "toggle_enabled": false,
			"auto_paused": true, "auto_paused_reason_key": "gp.refusal.insufficient_stones",
			"breakdown": {"total": 0.714, "steps": [
				{"op": "=", "label": "Base", "value": 1.0, "after": 1.0},
				{"op": "x", "label": "Qi Spiral Convergence ×1/(1+0.20(1+1))", "value": 0.714, "after": 0.714},
			]},
		}
		works_arr[1] = w1
	v_ab["works"] = works_arr
	v_ab["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "abode", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": false, "is_founded_sect_seat": false,
		"grade_drop_parity_active": true, "tho_cut": 0.30, "province_project_busy": false,
		"record": {
			"place_id": "pl_fix", "continent_id": 2, "place_name": "Thanh Phong Cốc",
			"kind": "dan_lo", "name": "Great Furnace", "name_key": "gp.kind.dan_lo.name",
			"name_han": "Đan Lô", "name_han_key": "gp.kind.dan_lo.name_han",
			"maintenance": "upkept", "holder_kind": "player", "holder_id": "player:p1", "holder_name": "Own Ground",
			"stage": 2, "max_stages": 3, "refinement": 0, "effective_stage": 2,
			"standing_state": "intact", "unpaid_seasons": 0, "ruin_seasons": 4, "damaged_stage": 0,
			"work_phase": "idle", "work_mode": "", "seasons_left": 0, "work_paused_unpaid": false,
			"upkeep_season": 338, "upkeep_cash": 169, "upkeep_kind": 169, "tho_cut": 0.30,
			"upkeep_breakdown": {"total": 338.0, "steps": [
				{"op": "=", "label": "Stage 2 base upkeep", "value": 483.0, "after": 483.0},
				{"op": "x", "label": "Earth (Thổ) affinity -30%", "pct": -30.0, "value": 0.70, "after": 338.0},
			]},
			"lever_breakdowns": [
				{"label_key": "gp.lever.seat_craft_divider", "value_text": "+12%",
					"breakdown": {"total": 12.0, "steps": [
						{"op": "=", "label": "Base per stage", "value": 6.0, "after": 6.0},
						{"op": "x", "label": "Stage 2", "value": 2.0, "after": 12.0},
					]}},
			],
			"perk_unlocked": false, "perk_status": "locked",
			"perk_name": "gp.kind.dan_lo.perk_name", "perk_desc": "gp.kind.dan_lo.perk_desc",
			"perk_breakdown": {"total": 1.0, "steps": []},
			"setback_breakdown": {"total": 0.0, "steps": []},
			"next_work": {
				"work_mode": "stage", "target_step": 3, "target_cost": 32000, "seasons": 3,
				"cost_breakdown": {"total": 32000, "steps": [{"op": "=", "label": "Stage 3 cost", "value": 32000, "after": 32000}]},
				"ok": true, "reason_key": "",
			},
		},
	}
	if _abode_screen != null and is_instance_valid(_abode_screen):
		_abode_screen.compact = false
	_open_full_fixture("abode", v_ab)


func _scroll_gp_abode_fixture() -> void:
	if _abode_screen == null or not is_instance_valid(_abode_screen):
		return
	var cut_node: Control = _abode_screen.find_child("TuLinhGpCutNote", true, false) as Control
	var card_node: Control = _abode_screen.find_child("MonumentActiveCard", true, false) as Control
	var sec_node: Control = _abode_screen.find_child("Section_monument", true, false) as Control
	if card_node != null and _abode_screen.scroll != null:
		var body_top: float = _abode_screen.body.get_global_rect().position.y
		var card_bot: float = card_node.get_global_rect().end.y - body_top
		var view_h: float = _abode_screen.scroll.size.y
		var min_scroll_for_card: int = maxi(0, int(ceil(card_bot + 16.0 - view_h)))
		if cut_node != null:
			var cut_y: float = cut_node.get_global_rect().position.y - body_top
			if card_bot - cut_y + 44.0 <= view_h:
				_abode_screen.scroll.scroll_vertical = maxi(min_scroll_for_card, int(cut_y) - 24)
				return
		if sec_node != null:
			var sec_y: float = sec_node.get_global_rect().position.y - body_top
			_abode_screen.scroll.scroll_vertical = maxi(min_scroll_for_card, int(sec_y) - 8)
		else:
			_abode_screen.scroll.scroll_vertical = min_scroll_for_card
	elif _abode_screen.has_method("jump_to"):
		_abode_screen.jump_to("monument")
