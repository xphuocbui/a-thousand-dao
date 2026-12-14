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
var _in_locale_refresh: bool = false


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


## Returns the HUD [MusicPlayerWidget] mounted beside the right navigation rail.
func music_player_widget() -> MusicPlayerWidget:
	return _music_player


## Returns the developer [DebugConsole] overlay mounted on this screen (`z_index = 100`).
func debug_console() -> _DebugConsole:
	return _debug_console


## Returns the [FightScreen] overlay owned by this screen (for [DebugConsole] VFX/ward inspection).
func debug_fight_screen() -> FightScreen:
	return _fight


## Opens [FightScreen] directly with a recorded or showcase fight DTO from [DebugConsole].
func debug_open_fight(dto: Dictionary, situation: String) -> void:
	if _tips != null:
		_tips.close_all()
	if _win != null and _win.visible:
		_win.close_panel()
	if _full != null and _full.visible:
		_close_full()
	_open_fight_screen(dto, situation)
	_update_hint_banner_visibility()


## Opens the live Event Card UI for the current `session.pending_event` from [DebugConsole].
func debug_show_pending_event() -> void:
	if session == null:
		return
	if _fight != null and _fight.visible:
		_fight.close_screen()
	if _full != null and _full.visible:
		_close_full()
	_show_event()


## Moves the map camera to [param place_id] after a [DebugConsole] teleport.
func debug_focus_place(place_id: String) -> void:
	if _map != null and place_id != "" and _map.has_method(&"jump_to_place"):
		_map.jump_to_place(place_id)


## Refreshes any currently open full-screen or floating window after a [DebugConsole] state mutation.
func debug_refresh_open_screens() -> void:
	if _full != null and _full.visible:
		_full.refresh()
	if _win != null and _win.visible:
		_win.refresh()


## Opens a game window or full screen by [DebugConsole] target name.
func debug_open_screen(screen_name: String) -> Dictionary:
	if _busy():
		return {"ok": false, "output": "Cannot open screen while a background job is running."}
	if session == null:
		return {"ok": false, "output": "No active GameSession."}
	var target: String = screen_name.strip_edges().to_lower()
	if _fight != null and _fight.visible:
		_fight.close_screen()
	match target:
		"character":
			_close_full()
			_open_window("character")
			return {"ok": true, "output": "Opened Character window."}
		"combat":
			_close_full()
			_open_window("character", "", "combat")
			return {"ok": true, "output": "Opened Character window (Combat tab)."}
		"dao_do":
			_open_full("dao_do")
			return {"ok": true, "output": "Opened Đạo Đồ full screen."}
		"sect":
			_close_full()
			_open_window("sect")
			return {"ok": true, "output": "Opened Sect window."}
		"inventory":
			_close_full()
			_open_window("inventory")
			return {"ok": true, "output": "Opened Inventory window."}
		"market":
			_close_full()
			_open_market(_here_id())
			return {"ok": true, "output": "Opened Market window."}
		"beasts":
			_close_full()
			_open_window("beasts")
			return {"ok": true, "output": "Opened Spirit Beasts window."}
		"talismans":
			_open_full("talismans")
			return {"ok": true, "output": "Opened Talismans workshop."}
		"refining":
			_open_full("refining")
			return {"ok": true, "output": "Opened Artifact Refining workshop."}
		"alchemy":
			_open_full("abode", "", "alchemy")
			return {"ok": true, "output": "Opened Cave Abode (Alchemy / Herb Field)."}
		"abode":
			_open_full("abode")
			return {"ok": true, "output": "Opened Cave Abode."}
		"rankings":
			_close_full()
			_open_window("rankings")
			return {"ok": true, "output": "Opened Power Rankings window."}
		"chronicle", "news":
			_close_full()
			_open_window("news")
			return {"ok": true, "output": "Opened Chronicle / News window."}
		"encyclopedia", "wiki":
			_close_full()
			_open_wiki("")
			return {"ok": true, "output": "Opened Encyclopedia (Wiki)."}
		"codex":
			_close_full()
			_open_window("codex")
			return {"ok": true, "output": "Opened Thiên Thư Codex."}
		"great_projects":
			_jump_to_abode_monument()
			return {"ok": true, "output": "Opened Great Projects / Abode Monument."}
		"travel", "places":
			_close_full()
			if not _places.visible:
				_toggle_places(_places_button)
			return {"ok": true, "output": "Opened Travel / Places panel."}
		"ascension":
			_open_full("tribulation", TribulationScreen.MODE_ASCENSION)
			return {"ok": true, "output": "Opened Lv 110 Ascension Ritual screen."}
		"tribulation":
			var preview_ok: bool = bool(GameQuery.tribulation_preview(session).get("active", false))
			var asc_ok: bool = bool(GameQuery.ascension_preview(session, _loc()).get("eligible", false))
			if preview_ok or not GameQuery.tribulation_result(session).is_empty():
				_open_full("tribulation", "confirm" if preview_ok else "result")
			elif asc_ok:
				_open_full("tribulation", TribulationScreen.MODE_ASCENSION)
			else:
				_open_full_fixture("tribulation", _tribulation_confirm_fixture())
			return {"ok": true, "output": "Opened Heavenly Tribulation screen."}
		"settings":
			_open_menu("settings", null, false)
			return {"ok": true, "output": "Opened Settings menu."}
		"relationships", "quests", "provinces", "economy":
			_close_full()
			_open_window(target)
			return {"ok": true, "output": "Opened %s window." % target}
	return {"ok": false, "output": "Unknown screen '%s'. Use `open list`." % screen_name}


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params)
	var out: String = fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


## Formats an action-result dictionary preferring localized `text_key` + `params` over raw English `lines[0]`
## (`Opus P2-1/P3-7`). Used across clue corroboration, guard/order updates, breakthrough toasts, and window replies.
func _format_action_result_line(res: Dictionary, fallback_default: String = "") -> String:
	var tkey: String = str(res.get("text_key", "")).strip_edges()
	var raw_params: Variant = res.get("params", {})
	if tkey == "" and res.get("line_meta") is Array:
		for raw_lm in Array(res.get("line_meta", [])):
			if raw_lm is Dictionary:
				var lm_k: String = str((raw_lm as Dictionary).get("text_key", (raw_lm as Dictionary).get("key", ""))).strip_edges()
				if lm_k != "":
					tkey = lm_k
					raw_params = (raw_lm as Dictionary).get("params", {})
					break
	var l: Loc = _loc()
	if tkey != "" and l != null and l.has_key(tkey):
		var loc_params: Dictionary = (raw_params as Dictionary).duplicate(true) if raw_params is Dictionary else {}
		if loc_params.has("art_id"):
			var aid: String = str(loc_params.get("art_id", "")).strip_edges()
			if aid != "":
				var art_rec: Dictionary = {}
				if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
					art_rec = Dictionary(Dictionary(gd.file("combat_library").get("arts", {})).get(aid, {}))
				if art_rec.is_empty():
					art_rec = {"name": aid}
				var art_nm: String = l.resolve_data("combat_library", aid, "name", art_rec)
				if not art_nm.is_empty() and not art_nm.begins_with("[MISSING:"):
					loc_params["art_id"] = art_nm
					loc_params["art"] = art_nm
					loc_params["art_name"] = art_nm
		return l.t(tkey, loc_params)
	var lines: Array = Array(res.get("lines", []))
	if not lines.is_empty():
		var first_s: String = str(lines[0]).strip_edges()
		if first_s != "":
			return first_s
	return fallback_default


func _localize_action_line(res: Dictionary, fallback_default: String = "") -> String:
	return _format_action_result_line(res, fallback_default)


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	if _connected_window != null and is_instance_valid(_connected_window):
		if _connected_window.size_changed.is_connected(_apply_scale):
			_connected_window.size_changed.disconnect(_apply_scale)
	_connected_window = null
	if loc != null and HudReadouts.active_loc() == loc:
		HudReadouts.set_active_loc(null)
	if _wm_close_intercepted:
		_wm_close_intercepted = false
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.set_auto_accept_quit(true)


const UI_FILE := "ui_hud"
const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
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
const _SaveCoord := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")
const _ShotHarness := preload("res://src/ui/greybox/map_shot_harness.gd")
const _DebugConsole := preload("res://src/ui/debug/debug_console.gd")
const _PlaceLandPlate := preload("res://src/ui/windows/place_land_plate.gd")
const _MapContextMenu := preload("res://src/ui/windows/map_context_menu.gd")

var gd: GameData
var session: GameSession
var turn: TurnController
## Opens the Rosewood Title/Landing screen on interactive launch (bypassed in headless/test/shot runs or when false).
var open_title_on_boot: bool = true
var _cfg: Dictionary = {}
var _job := BackgroundCall.new()
var _job_kind: String = ""
const _FIGHT_PREP_ACTIONS := [
	"set_fight_prep_talisman",
	"set_phu_bao_safety_latch",
	"set_fight_prep_choice",
	"apply_advisor_prep_preset",
	"set_combat_belt_pill",
	"set_fight_prep_beast_active",
	"set_fight_prep_colony_deploy",
	"set_diagram_preset",
]
var _fight_prep_inline_action: String = ""
var _pending_clear_fight_prep: bool = false
var _pending_fight_prep_cancel: Dictionary = {}
var _pending_post_clear_reopen_event: bool = false
var _pending_post_clear_action: Dictionary = {}
var _prep_odds_preview_token: int = 0
var _prep_odds_preview_active_token: int = 0
var _prep_action_last_odds: Dictionary = {}
var _preflight_on_cancel: Callable = Callable()
var _pending_retreat_wake_prefs: Dictionary = {}
var _benchmark_target: String = ""
var _last_turn_msec: int = -100000
var _args: PackedStringArray = []

var _map := MapView.new()
var _continent_grid: ContinentGrid = null
var _context_menu := _MapContextMenu.new()
var _loading := ColorRect.new()
var _loading_label := Label.new()
const BAR_TOP := 16.0  # Z1's top edge: edge_margin (hud.md Layout Zones, safe zone)
var _bar_h: float = 56.0  # top_bar_height (ui_hud.json; applied by _apply_topbar)
var _z1 := Control.new()
var _z1_boxes := HBoxContainer.new()
var _strip := TextureRect.new()  # the carved strip, tiled sideways (art bible 7.13)
var _dividers: Array[TextureRect] = []
var _sect_divider: TextureRect = null  # hidden with the contextual sect box
var _cartouche := TextureRect.new()  # element 3's frame
var _season_icon := TextureRect.new()
var _season_tex: Dictionary = {}  # season index -> its medallion
var _alert_row := _AlertRow.new()
var _hint_banner := _OnboardingHintBanner.new()
var _reminder_pip := PanelContainer.new()
var _reminder_pip_lbl := Label.new()
var _reminder_pip_icon: TextureRect = null
var _reminder_pip_sb_norm: StyleBoxFlat = null
var _reminder_pip_sb_hov: StyleBoxFlat = null
var _z3 := PanelContainer.new()
var _z4 := BoxContainer.new()
var _z4_modes_row := HBoxContainer.new()
var _z4_controls_row := HBoxContainer.new()
var _z5 := PanelContainer.new()
var _mode_buttons: Dictionary = {}  # map mode key ("", "development", "goods") -> Button
var _active_map_mode: String = ""
var _mode_legend := PanelContainer.new()
# Z1 resource boxes (design/ux/hud.md elements 2, 8, 10, 33-35; CJK/geometric fallbacks stand in when painted icons absent)
var _stones := ResourceBox.new("Linh thạch", "◆")
var _box_life := ResourceBox.new("Lifespan", "壽")
var _box_cult := ResourceBox.new("Cultivation", "道", 288.0, true)
var _box_power := ResourceBox.new("Rating", "武")
var _box_renown := ResourceBox.new("Renown", "名")
var _box_sect := ResourceBox.new("Sect contribution", "宗")
var _seen_index: int = -1  # the season the last refresh saw
var _season_shot: int = -1  # --season=N in shots: the season whose snow the map shows (-1 = the clock's)
var _seen_player: String = ""  # a new life (succession) clears the baseline
var _last_ripple_session_ref: WeakRef = null
var _last_ripple_player: String = ""
var _last_ripple_location: String = ""
var _last_ripple_season_idx: int = -1
var _world_markers_session_ref: WeakRef = null
var _world_markers_rev: int = -1
var _seen_values: Dictionary = {}
var _baseline: Dictionary = {}  # each box's change from the last resolution (hud.md Resource box: the change)
var _season := Label.new()
var _focus := Button.new()
var _zoom_button := Button.new()
var _comparison := FocusComparison.new()
var _zones: Array = []  # Z1-Z5 controls: bubbles are hidden under them
var _trip_key: String = ""
var _trip_cache: Array = []
var _end_turn := Button.new()
var _end_turn_icon_rect: TextureRect = null
var _end_turn_lbl: Label = null
var _turn_note := Label.new()
var _turn_note_panel := PanelContainer.new()
var _sheet_button := Button.new()
var _portrait := Button.new()
var _hud_portrait_src: Texture2D = null
var _hud_portrait_realm_index: int = -2
var _hud_btn_face: StyleBoxFlat = null
var _hud_btn_hover: StyleBoxFlat = null
var _hud_btn_pressed: StyleBoxFlat = null
var _hud_realm_crest_badge: PanelContainer = null
var _hud_realm_crest: TextureRect = null
var _portrait_name_ribbon: PanelContainer = null
var _portrait_name_lbl: Label = null
var _outliner_portrait_cache: Dictionary = {}
var _panel := TextPanel.new()
var _province := ProvinceWindow.new()  # the province window in the host (design/ux/province-panel.md, draft)
var _fight := FightScreen.new()
var _people_list := VBoxContainer.new()
var _places := PlacesPanel.new()
var _places_button: Button = null
var _win := WindowHost.new()  # Z6 windows (src/ui/windows/; ui_windows.json): character sheet, ...
var _wcfg: Dictionary = {}  # ui_windows.json
var _win_buttons: Dictionary = {}  # window kind -> its Z2 button
var _win_btn_meta: Dictionary = {}  # window kind -> {label, key, built, badge}
var _z2_box: GridContainer = null
var _z2_dividers: Array[Control] = []
var _z2_outliner_btn: Button = null
var _z2_outliner_badge: Control = null
var _news_unread_badge: Control = null
var _news_unread_label: Label = null
var _news_seen_ids: Dictionary = {}
var _news_seen_world_key: String = ""
var _news_unread_count: int = 0
var _outliner_plate: PanelContainer = null
var _rail_compact: bool = false
var _win_action: String = ""  # the window action whose job runs
var _win_args: Array = []
var _last_action_line: String = ""  # the last window action's first answer line (the actions smoke)
var _menu := GameMenu.new()  # design/ux/game-menu.md
var _debug_console := _DebugConsole.new()  # Paradox/CK3-style Backtick (`) Developer Debug Console (z_index = 100)
var _audio := AudioManager.new()  # System #38 Audio (src/ui/audio/, ADR-0006)
var _music_player := MusicPlayerWidget.new()  # HUD music player beside Z2 (System #38 Audio)
var _active_fight_winner: String = ""
var _fight_result_sfx_played: bool = false
## FP-08: true once _ready armed `set_auto_accept_quit(false)` so an OS close (Alt+F4 / window ×) autosaves first.
var _wm_close_intercepted: bool = false
## FP-08 re-entrancy guard: set by the first OS close; a second close while the autosave runs forces the quit.
var _quitting_in_progress: bool = false
## FP-05: true while the survived tribulation result plays the post-storm calm (after_the_tribulation_rain).
var _trib_calm_music_active: bool = false
## FP-74: true while an ended One Life Ascension playthrough plays the post-tribulation calm track.
var _ascended_end_music_active: bool = false
## FP-21a: the last Định Đoạt Sinh Tử pick (true = execute, false = spare) for the mercy-resolution cue.
var _mercy_kill_choice: bool = false
var _last_music_sect_key: String = ""
var _last_music_sect_at_war: bool = false
var _last_music_in_calamity: bool = false
var _full := FullScreenHost.new()  # full screens (hud.md Layout Zones): the abode, Đạo Đồ, tribulation, succession
var _dao_do_screen := DaoDoScreen.new()  # design/ux/dao-do-view.md
var _tribulation_screen := TribulationScreen.new()  # design/gdd/thien-kiep.md (AC-TK-80..83)
var _succession_screen := SuccessionScreen.new()  # design/gdd/codex-karmic-carryover.md (AC-CK-18)
var _refining_screen := _RefiningWindow.new()  # design/ux/refining-window.md (AC-AR-17)
var _talisman_screen := _TalismanScreen.new()  # design/ux/talisman-screen.md (m1-tl-007)
var _sealing_strip := VBoxContainer.new()  # Z5 active Phù Bảo sealing progress strip
var _sealing_label := Label.new()
var _sealing_bar := ProgressBar.new()
var _sealing_stop_btn := Button.new()
var _sealing_step_btn := Button.new()
var _sealing_inspect_btn := Button.new()
var _sealing_cancel_btn := Button.new()
var _sealing_cancel_armed: bool = false
var _multi_strip := VBoxContainer.new()  # Z5 stepped multi-season strip (ClosedDoor / RetreatUntilRipe)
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
var _multi_user_paused: bool = false
var _multi_stop_latched: bool = false
var _multi_stop_reason: String = ""
var _multi_digest_lines: Array = []
var _multi_auto_countdown: float = -1.0
var _sealing_auto_countdown: float = -1.0
var _pending_prep_choice_index: int = -1
var _pending_confirmed_prep_choice: int = -1
var _pending_prep_action: Dictionary = {}
var _pending_confirmed_prep_action: Dictionary = {}
var _pending_post_fight_choice: Dictionary = {}
var _pending_post_fight_quest: Dictionary = {}
var _pending_post_fight_interact: Dictionary = {}  # FP-33: defer spar/challenge reply & succession until _fight.closed
var _talk_verb: String = ""  # FP-33: active NPC verb ("spar" vs "challenge") for fight subtitle
var _pending_birth_chronicle: Array = []  # FP-17: cached ng_res.lines while PerkPickerOverlay is open
var _wiki_suspended_full: bool = false  # FP-18: preserve open _full workshop when opening Wiki (F1 / [Wiki])
var _was_tips_open_for_hint: bool = false  # FP-18: restore Turn-1 Focus hint immediately when hover tooltip closes
var _last_abode_hint_section: String = ""  # FP-18: active Abode tab tracked for field/alchemy vs abode hint
var _closed_door_until_bottleneck: bool = false  # FP-29: "To Bottleneck" toggle state in FocusComparison
var _draft_closed_door_years: int = 1  # Modal-local draft duration committed only on Confirm
var _draft_until_bottleneck: bool = false  # Modal-local draft "To Bottleneck" flag committed only on Confirm
var _theme_built_hidpi: bool = false  # Tracks whether RosewoodTheme was built for >=1.5x HiDPI assets
var _theme_applied_once: bool = false
var _outliner_stack: VBoxContainer = null  # FP-36: stacks _first_steps_card above _outliner inside _outliner_plate
var _first_steps_card: PanelContainer = null  # FP-36: Turn 1-12 dismissible 4-item orientation compass
var _first_steps_dismissed: bool = false
var _first_steps_done: Dictionary = {}
const CLOSED_DOOR_YEAR_CHOICES := [1, 3, 5, 10]
var _abode_screen: AbodeScreen = null
var _snoozed_alert_ids: Dictionary = {}  # alert_id -> true (cleared on season advance / new life)
var _muted_alert_kinds: Dictionary = {}  # kind -> true (synced with GameMenu Notification Settings)
var _ignored_alert_seasons: Dictionary = {}  # alert_id -> seasons unacknowledged while still active
var _last_alerts: Array = []  # latest sorted Advisor.alerts(session)
var _hint_shown_keys: Dictionary = {}  # "season:screen_open_id:hint_id" -> true (rate-limit)
var _screen_open_id: int = 0  # increments on window/full-screen open (not locale rebuild)
var _tooltip_opened_once: bool = false
var _tooltip_locked_once: bool = false
var _pre_action_snap: Dictionary = {}  # snapshot before 0-season window action (for action toasts)
var _pre_action_season_idx: int = -1
var _event_preview_override: Dictionary = {}  # temporary Foreseen Event Card prep override
var _event_preview_event_key: String = ""
var _event_preview_choice: int = -1
var _event_preview_token: int = 0
var _event_preview_active_token: int = 0
var _current_event_view: Dictionary = {}
var _current_event_odds: Array = []
var _last_chosen_event: Dictionary = {}
var _last_chosen_index: int = -1
var _beasts_win: GameWindow = null  # design/ux/beasts-window.md (m1-sb-009, hotkey B)
var _mat_picker: Control = _CompanionMaterialPicker.new()  # Z7 multi-item material picker (advance_beast / evolve_swarm)
var _perk_picker: PerkPickerOverlay = _PerkPickerOverlay.new()  # Z7 Birth / Succession Destiny Perk picker (m2-pe-006)
var _way_glimpse_modal: WayGlimpseModal = _WayGlimpseModal.new()  # Z7 The Way (Đạo) glimpse modal (m3-way-004)
var _z7_modal_holder: CenterContainer = null  # Z7 Natal / Tame decision window container over _dim
var _z7_modal_opener: Control = null
var _codex_store: CodexStore = null  # profile-level Thiên Thư store (user://codex.json in play, "" in test runs)
var _achievement_store: AchievementStore = null  # profile-level Thành Tựu store (user://achievements.json in play, "" in test runs)
var _toast_stack := ToastStack.new()  # bottom-centre HUD toast stack above Z4 (hud.md:263, 731, 747)
const GP_BANNER_SECONDS := 4.5  # hud.md gp_banner_seconds (4.5 s, hover-pausable, non-blocking)
var _gp_banner := PanelContainer.new()  # non-blocking Great Project news banner above Z4 (AC-HUD-GP-05)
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
var _season_earned_achievements: Array[Dictionary] = []  # echoed in Season Summary "This season" (hud.md:733)
var _pending_bt_args: Array = []  # breakthrough args forwarded into TribulationScreen confirmation
var _return_to_tribulation: bool = false  # Watch Fight returns focus to TribulationScreen on close
var _tree_queue: Array = []  # the plan's marks still to open (one tree_allocate job each)
var _tree_lines: Array = []
var _tree_step_kinds: Array[String] = []  # opened Đạo Đồ node kinds accumulated across a tree_apply batch (MP-37)
var _tree_mastery_queue: Dictionary = {}  # staged masteries to commit after _tree_queue completes
var _menu_dim := ColorRect.new()
var _settings: PlayerSettings = null  # user://settings.cfg (none in test runs)
var _save_target: Dictionary = {}  # {name, slot} of the save whose job runs
var _quit_after_save: bool = false
var _quit_mode: String = ""  # "" | "save_and_quit" | "autosave_and_quit"
var _autosave_last_index: int = 0  # last ring slot 1..K used by rolling autosave
var _autosave_seasons_since: int = 0  # completed turns since last rolling autosave
var _shutdown_jobs: Array[BackgroundCall] = []  # off-thread old.shutdown() workers reaped in _process() & on close
var _focus_baselines: Dictionary = {}  # ADR-0007 Phase C UI-only focus risk baselines
var _once_per_bottleneck: bool = false  # ADR-0007 Phase C once-per-bottleneck stop flag
var _once_per_lifespan: bool = false  # ADR-0007 Phase C <=10% lifespan warning ack flag
var _fatal_error_panel: Control = null  # unthemed startup data-error screen (ADR-0012)
var _profile_notice_panel: PanelContainer = null  # non-auto-dismissing quarantine alert (ADR-0011)
var _profile_notices_shown: Array[String] = []  # notices drained from CodexStore / AchievementStore at startup
var _wiki_button: Button = null
var _menu_button: Button = null
var _borders_button := Button.new()
var _names_button := Button.new()
var _mode_btn_raw: Dictionary = {}  # mode key -> canonical mode name for locale sync
var _mode_btn_tips: Array[Array] = []  # [Button, tip_key] for Z4 map mode buttons (incl. unbuilt)
var _zoom_ctrl_tips: Array[Array] = []  # [Button, tip_key] for Z4 zoom − / + / fit buttons
var _outliner := OutlinerPanel.new()  # design/ux/outliner.md (Z2, under the window buttons)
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
var _fight_person: String = ""  # the person whose sheet stepped aside for a practice fight
var _person_after_fight: bool = true  # GameQuery.known_places of the last refresh
var _connected_window: Window = null
var _session_shut_down: bool = false
var _hud_tip_cache_session_ref: WeakRef = null
var _hud_tip_cache_rev: int = -1
var _hud_tip_cache_snap: Dictionary = {}
var _hud_tip_cache_res: Dictionary = {}
var _hud_tip_cache_req: float = 0.0
var _hud_tip_cache_rate: Dictionary = {}
var _hud_tip_cache_life: Dictionary = {}
var _hud_tip_cache_rebuilds: int = 0
var _boot_completed: bool = false
var _boot_deferred_frames: int = 0
var _succession_music_active: bool = false
var _ascension_climax_music_active: bool = false
var _travel_safe_roads: bool = false
var _preflight_guard_panel: PanelContainer = null
var _preflight_bypass_once: bool = false
var _last_season_ripple_msec: int = -1000
var _multi_wake_detail: Dictionary = {}
var _multi_intervention_card: PanelContainer = null
var _multi_intervention_title: Label = null
var _multi_intervention_body: Label = null
var _multi_intervention_view_btn: Button = null
var _multi_intervention_meditate_btn: Button = null
var _multi_intervention_end_btn: Button = null
var _multi_intervention_continue_btn: Button = null
var _multi_intervention_view_kind: String = ""
var _multi_intervention_view_subject: String = ""
var _prep_odds_debounce_timer: Timer = null
var _prep_odds_pending_choice_idx: int = -1
var _prep_odds_pending_enemy_id: String = ""
var _prep_odds_pending_situation: String = "foreseen"
var _prep_odds_pending_pure_arena: bool = false
var _prep_toggle_queue: Array[Dictionary] = []
var _fight_prep_edits_in_flight: bool = false
var _brew_batch_preflight_approved: bool = false
var _last_travel_preview_key: String = ""
var _suppress_next_news_cta_action: String = ""

const RETREAT_RIPPLE_MIN_INTERVAL_MS := 500
const WAR_ROOM_ODDS_DEBOUNCE_SEC := 0.25


func _init() -> void:
	_people_list.visible = false


func _ready() -> void:
	if _args.is_empty():
		_args = OS.get_cmdline_user_args()
	if _is_live_interactive_run():
		# FP-08: Alt+F4 / the window × now reach _notification(NOTIFICATION_WM_CLOSE_REQUEST) without auto-quitting,
		# so the rolling autosave can run first (every path there ends in get_tree().quit()).
		get_tree().set_auto_accept_quit(false)
		_wm_close_intercepted = true
	_ui_scale_pct = int(_arg_value("--ui-scale", "100"))
	_apply_scale()
	var win: Window = get_window()
	if win != null and not win.size_changed.is_connected(_apply_scale):
		win.size_changed.connect(_apply_scale)
		_connected_window = win
	_build_layout()
	# FP-55b: show branded Rosewood splash immediately on frame 1; defer heavy JSON/map cold boot by 1 rendered frame
	# strictly on live interactive launches (headless, --shots, tests, and injected gd/session stay synchronous).
	_show_loading("…")
	if _should_defer_cold_boot():
		_boot_deferred_frames = 2
		return
	_complete_cold_boot()


func _should_defer_cold_boot() -> bool:
	if session != null or gd != null:
		return false
	if not _is_live_interactive_run():
		return false
	return true


func _complete_cold_boot() -> void:
	if _boot_completed:
		return
	_boot_completed = true
	_boot_deferred_frames = 0
	var data_dir: String = _arg_value("--data-dir", "res://assets/data")
	if gd == null:
		gd = GameData.load_from(data_dir)
	var auto_quit_on_err: bool = (
		_is_test_run() or DisplayServer.get_name() == "headless" or _args.has("--quit-on-error")
	)
	if _handle_startup_data_errors(gd, auto_quit_on_err):
		return
	_cfg = gd.file(UI_FILE)
	_alert_row.configure(_cfg)
	_setup_windows()
	if _loading.visible:
		_loading_label.text = _t("ui.map.generating_the_world")
	_tips.configure(_cfg.get("tooltips", {}))
	var fight_cfg_v: Variant = _cfg.get("fight_screen", {})
	var fight_cfg: Dictionary = (fight_cfg_v as Dictionary).duplicate() if fight_cfg_v is Dictionary else {}
	fight_cfg["engine_rules"] = GameQuery.combat_engine_rules(gd)
	_fight.set_audio_manager(_audio)
	_fight.configure(fight_cfg, gd)
	_debug_console.configure(self, func() -> GameSession: return session, gd)
	if _settings != null and _arg_value("--ui-scale", "") == "":
		_ui_scale_pct = int(float(_settings.value("ui_scale")))
	_apply_scale()
	# the Rosewood theme (art bible 7.10-7.12): wood for the HUD, parchment for the windows, tooltips and the fight
	_apply_rosewood_theme(false)
	_layout_right_rail.call_deferred()
	_layout_bottom_toolbar.call_deferred()
	_tips.chain.resolve = func(key: String) -> Dictionary:
		return TooltipLayer.term_content(gd.file("ui_terms").get("terms", {}), key)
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
	_codex_store = CodexStore.new(_codex_path())
	_achievement_store = AchievementStore.new(_achievements_path())
	_drain_profile_notices()
	if _should_open_title_on_boot():
		var title_grid := ContinentGrid.from_continent(gd)
		if title_grid.errors.is_empty():
			_continent_grid = title_grid
			_update_map_safe_margins()
			_map.setup(title_grid, _greybox(), float(_bubble_cfg().get("region_zoom", 4.0)))
		_loading.visible = false
		_z1.visible = false
		_set_zones_shown(false)
		_open_title_screen()
		# FP-46: suppress outdoor map ambience on the Title Screen (silent ambience bed).
		_audio.set_ambience("")
		_sync_music_context()
		return
	var seed_v: int = int(_arg_value("--seed", str(_greybox().get("seed", 7))))
	_job_kind = "new_game"
	_world_start_msec = Time.get_ticks_msec()
	_job.start(_new_game.bind(seed_v, _loc().active_locale()))
	if _args.has("--demo"):
		_run_demo.call_deferred()


## True when normal interactive boot should display the Rosewood Title/Landing screen instead of auto-booting.
## Strictly false for headless, `--shot-and-quit`, `--shots`, `--demo`, `--windowed-run`, `--no-title`, `--seed`,
## bench runs, injected sessions, or explicit `open_title_on_boot == false`.
func _should_open_title_on_boot() -> bool:
	if not open_title_on_boot or session != null:
		return false
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		return false
	if _is_test_run() or _arg_value("--shots", "") != "":
		return false
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(_args)
	if (
		all_args.has("--no-title")
		or _arg_value("--seed", "") != ""
		or int(_arg_value("--pan-bench", "0")) > 0
		or all_args.has("--bench")
	):
		return false
	return true


## Opens the Rosewood Title/Landing overlay using current profile saves.
func _open_title_screen() -> void:
	_close_context_menu()
	_tips.close_all()
	var rows: Array = _save_rows()
	_menu.saves = rows
	var latest: Dictionary = {}
	for raw_r in rows:
		if raw_r is Dictionary and bool((raw_r as Dictionary).get("ok", true)):
			latest = raw_r as Dictionary
			break
	_menu.seed_text = ""
	_menu.footer_text = ""
	_menu.read_only_ended = false
	_menu.open_title_screen(not latest.is_empty(), latest)
	_update_hint_banner_visibility()


func _on_title_continue_latest(slot: String) -> void:
	if slot == "":
		return
	_on_load_requested(slot)


func _on_title_codex() -> void:
	if _job_busy():
		return
	_menu.close_menu()
	_open_window("codex", "", "", null)


func _reopen_title_if_sessionless() -> void:
	if (
		is_inside_tree()
		and session == null
		and not _job_busy()
		and (_menu == null or not _menu.visible)
		and (_win == null or not _win.visible)
		and (_full == null or not _full.visible)
	):
		_open_title_screen()


## Fail-fast startup guard (ADR-0012 §3.4 / AC-DC-13): checks `data.registry.errors` before theme
## building or worldgen, shows an unthemed fatal error panel, logs to stderr, and quits non-zero
## in automated/headless modes. Returns true when startup must halt.
func _handle_startup_data_errors(data: GameData, auto_quit: bool = false) -> bool:
	var errs: PackedStringArray = (
		PackedStringArray(["GameData registry failed to initialize."])
		if (data == null or data.registry == null)
		else data.registry.errors
	)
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
	var panel := _W.panel(
		center, _W.sb(Color(0.14, 0.08, 0.08, 1.0), Color(0.85, 0.30, 0.25, 1.0), 2, 6, 18.0), "FatalDataErrorPanel"
	)
	panel.custom_minimum_size = Vector2(640, 320)
	var vbox := _W.vbox(panel, 10)
	_W.lbl(vbox, "Failed to load game data", 22, Color(1.0, 0.85, 0.78, 1.0), false, &"", "FatalDataErrorTitle")
	_W.wlbl(vbox, "Startup halted because one or more data files under assets/data/ are invalid:")
	var sc := _W.scroll(vbox, "", ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_AUTO, false, true)
	sc.custom_minimum_size = Vector2(600, 180)
	_W.wlbl(sc, "\n".join(errs), 0, null, &"", "FatalDataErrorBody", true).custom_minimum_size = Vector2(580, 0)
	_W.btn(
		vbox,
		"Quit",
		func():
			if is_inside_tree():
				get_tree().quit(1),
		"FatalDataQuitButton"
	)
	_fatal_error_panel = backdrop


## Drains one-time startup quarantine/path notices from CodexStore and AchievementStore and displays
## any non-empty notices in a persistent, non-auto-dismissing UI alert (ADR-0011 §§2.6 & 5).
func _drain_profile_notices() -> Array[String]:
	var notices: Array[String] = []
	for st in [_codex_store, _achievement_store]:
		if st != null:
			var n: String = st.take_notice()
			if n != "":
				notices.append(n)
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
	var panel := _W.panel(
		null, _W.sb(Color(0.20, 0.12, 0.08, 0.97), Color(0.88, 0.65, 0.25, 1.0), 2, 6, 14.0), "ProfileNoticeAlert"
	)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_top = BAR_TOP + _bar_h + 12.0
	panel.offset_left = -320.0
	panel.offset_right = 320.0
	panel.custom_minimum_size = Vector2(640, 0)
	panel.z_index = 60
	var vbox := _W.vbox(panel, 8)
	_W.lbl(vbox, _t("ui.map.profile_data_notice"), 18, Color(0.98, 0.84, 0.45, 1.0), false, &"", "ProfileNoticeTitle")
	var msg := _W.wlbl(vbox, "\n\n".join(notices), 0, Color("#F4EAD0"), &"", "ProfileNoticeBody")
	msg.custom_minimum_size = Vector2(600, 0)
	msg.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	var btn_row := _W.hbox(vbox)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	_W.btn(
		btn_row,
		_t("ui.common.dismiss"),
		_dismiss_profile_notice,
		"DismissProfileNotice",
		&"",
		Vector2.ZERO,
		_t("ui.map.dismiss_this_profile_notice_esc")
	)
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


## Builds and applies RosewoodTheme (paper + wood) for the current UiScale HiDPI tier (1x vs 2x).
func _apply_rosewood_theme(is_live_rebuild: bool = false) -> void:
	var tcfg: Dictionary = _cfg.get("theme", {})
	var paper: Dictionary = RosewoodTheme.build(tcfg, {}, "paper")
	var wood: Dictionary = RosewoodTheme.build(tcfg, {}, "wood")
	_theme_built_hidpi = UiThemeAssets.use_hidpi(UiThemeAssets.active_scale_factor())
	_theme_applied_once = true
	if not is_live_rebuild:
		for e in paper.errors:
			push_warning("theme: " + str(e))
	theme = wood.theme
	for w in [_panel, _places, _centre, _comparison, _win, _menu, _mat_picker, _perk_picker, _way_glimpse_modal]:
		if w != null:
			(w as Control).theme = paper.theme
			(w as Control).theme_type_variation = &"WindowPanel"
	if _z7_modal_holder != null:
		_z7_modal_holder.theme = paper.theme
	if _tips != null:
		_tips.theme = paper.theme
	if _full != null:
		_full.theme = paper.theme  # a board under the top bar with a parchment column (its own variations)
	if _win != null and _win.has_method("refresh_theme_chrome"):
		_win.refresh_theme_chrome()
	_region_font = paper.fonts.heading
	if _fight != null:
		_fight.apply_theme(paper.theme, str(tcfg.get("wood_texture", "")), str(_cfg.get("topbar", {}).get("strip", "")))
	LinkStyle.set_fonts(paper.fonts.strong, paper.fonts.italics)
	if not is_live_rebuild:
		LinkStyle.configure(_cfg.get("link_styles", {}))
	_apply_topbar(paper.fonts.strong)
	# The date cartouche carries a tooltip on hover; keep warm gold lettering without a cluttering underline.
	_season.add_theme_color_override("font_color", Color("#E8C268"))
	_style_z5_end_turn()


## Applies the scaling rule (UiScale) to the window: a smaller window gives less room, never smaller text, and the
## layout area never drops below 1280×720. Runs at start and on every resize; the saved setting is kept.
func _apply_scale() -> void:
	if _scaling:
		return  # setting the content scale raises size_changed again
	var win: Window = get_window()
	if win == null:
		return
	_scaling = true
	if win.min_size != Vector2i(UiScale.MIN_W, UiScale.MIN_H):
		win.min_size = Vector2i(UiScale.MIN_W, UiScale.MIN_H)
	if win.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if win.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND:
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if win.content_scale_size != win.size:
		win.content_scale_size = win.size
	var f: float = UiScale.factor(_ui_scale_pct, win.size.x, win.size.y)
	if not is_equal_approx(win.content_scale_factor, f):
		win.content_scale_factor = f
	_scaling = false
	var want_hidpi: bool = UiThemeAssets.use_hidpi(f)
	if _theme_applied_once and want_hidpi != _theme_built_hidpi and not _cfg.is_empty():
		_apply_rosewood_theme(true)
	_layout_right_rail.call_deferred()
	_layout_bottom_toolbar.call_deferred()
	_sync_compact_windows.call_deferred(true)
	_position_alert_row.call_deferred()


## --shot-and-quit=<path>: closes the first summary, saves one frame of the map screen and quits, printing the window
## size, the layout size and the content scale (the scaling rule's on-screen check).
func _shot_and_quit(path: String) -> void:
	await _ShotHarness.run(self, path)


func _greybox() -> Dictionary:
	return _cfg.get("greybox", {})


func _bubble_cfg() -> Dictionary:
	return _cfg.get("bubbles", {})


## True for a live, interactive player run: a real window (not headless) and none of the automated, screenshot or
## bench flags (--demo, --shot-and-quit, --windowed-run, --shots, --bench, --pan-bench). Gates player-only pacing
## such as the step-by-step tribulation reveal (FP-05) and the OS-close autosave (FP-08), so screenshot runs and
## unit tests stay deterministic.
func _is_live_interactive_run() -> bool:
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		return false
	if _is_test_run() or _arg_value("--shots", "") != "":
		return false
	return not _args.has("--bench") and int(_arg_value("--pan-bench", "0")) <= 0


## True for automated / windowed test runs (--demo, --shot-and-quit, --windowed-run):
## isolates all five persistent stores simultaneously (ADR-0011 §5, AC-SL-27).
func _is_test_run() -> bool:
	return _args.has("--demo") or _arg_value("--shot-and-quit", "") != "" or _args.has("--windowed-run")


## Path for the profile-level Codex store: --codex-file wins; test runs stay in-memory (""); real play uses user://codex.json.
func _codex_path() -> String:
	var custom: String = _arg_value("--codex-file", "")
	return custom if custom != "" else ("" if _is_test_run() else "user://codex.json")


## Resolves the profile-level AchievementStore path for CLI user [param args]:
## `--achievements-file <path>` (or `=<path>`) always wins; missing path after `--achievements-file`
## isolates cleanly to in-memory `""` without touching `user://achievements.json`; test runs stay
## in-memory `""`; real play uses `user://achievements.json` (ADR-0011 §5, AC-AC-05).
static func resolve_achievements_path(args: PackedStringArray) -> String:
	var res: Dictionary = AchievementStore.resolve_path_from_args(args)
	if not bool(res.get("ok", false)):
		printerr(
			(
				"%s; isolating to in-memory achievements store"
				% str(res.get("error", "--achievements-file: missing file path"))
			)
		)
		return ""
	return str(res.get("path", ""))


## Path for the profile-level AchievementStore for this launch's [member _args].
func _achievements_path() -> String:
	return resolve_achievements_path(_args)


func _make_llm(locale_code: String) -> LlmService:
	var llm := LlmService.new(gd)
	llm.enabled = false
	if locale_code != "":
		llm.sync_language(locale_code)
	return llm


func _new_game(seed_v: int, locale_code: String = "") -> Dictionary:
	var llm := _make_llm(locale_code)
	var s := GameSession.new(gd, llm, null, _codex_store, _achievement_store)
	var grid := ContinentGrid.from_continent(gd)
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
					"grid": grid,
					"result":
					{
						"ok": true,
						"lines": Array((parsed as Dictionary).get("lines", [])),
						"newly_earned_achievements": Array(loaded.get("newly_earned_achievements", []))
					}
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
func _new_game_with_spec(seed_v: int, spec: Dictionary, locale_code: String = "") -> Dictionary:
	var llm := _make_llm(locale_code)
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
	return (_args.has("--demo") or _arg_value("--shot-and-quit", "") != "") and not _args.has("--ratings-on")


## The test world cache for [param seed_v]: user://world_cache_<seed>_<data signature>.json, where the signature changes
## whenever a data file under res://assets/data changes; "" outside test runs (a real game always generates).
func _world_cache_path(seed_v: int) -> String:
	if not (_args.has("--demo") or _args.has("--world-cache") or _arg_value("--shot-and-quit", "") != ""):
		return ""
	var dir := DirAccess.open("res://assets/data")
	if dir == null:
		return ""
	var sig: int = 0
	for f in dir.get_files():
		if f.ends_with(".json"):
			sig = hash(str(sig) + f + str(FileAccess.get_modified_time("res://assets/data/" + f)))
	return "user://world_cache_%d_%x_r%d.json" % [seed_v, sig & 0xFFFFFFFF, 0 if _ratings_off() else 1]


func _process(delta: float) -> void:
	if not _boot_completed:
		if _boot_deferred_frames > 0:
			_boot_deferred_frames -= 1
			if _boot_deferred_frames == 0:
				_complete_cold_boot()
		return
	_reap_shutdown_jobs(false)
	_process_dim()
	_fill_place_routes()
	tick_gp_banner(delta)
	_tick_multi_auto_stepper(delta)
	# FP-18: sync hint_tooltip_pin strictly while a tooltip is open, and sync Abode tab hints on jump.
	var tips_open_now: bool = _tips != null and _tips.is_open()
	if tips_open_now != _was_tips_open_for_hint:
		_was_tips_open_for_hint = tips_open_now
		if session != null and not _busy() and not _tooltip_locked_once:
			_refresh_onboarding_hint()
	if _full != null and _full.visible and _abode_screen != null and _full.current() == _abode_screen:
		var abode_sec_now: String = _abode_active_section()
		if abode_sec_now != _last_abode_hint_section:
			_last_abode_hint_section = abode_sec_now
			if session != null and not _busy():
				_refresh_onboarding_hint()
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
		"way_reroll_glimpse":
			_on_way_reroll_glimpse_done(out)
		"event_preview":
			_on_event_preview_done(out)
		"prep_action_preview":
			_on_prep_action_preview_done(out)
		"reopen_event_previews":
			_on_reopen_event_previews_done(out)
		"multi_run":
			_on_multi_run_done(out)
		"fight_prep_inline":
			_on_fight_prep_inline_done(out)
		"clear_fight_prep":
			_on_clear_fight_prep_done(out)
		"clue_action":
			_on_clue_action_done(out)
		"retreat_wake_prefs":
			_on_retreat_wake_prefs_done(out)
		"benchmark_vs_reference":
			_on_benchmark_done(out)
	_flush_deferred_async_jobs()


func _on_world_ready(out: Dictionary) -> void:
	if (
		OS.is_debug_build()
		and (
			DisplayServer.get_name() == "headless"
			or _args.has("--demo")
			or int(_arg_value("--pan-bench", "0")) > 0
			or _args.has("--bench")
		)
	):
		print("World ready in %d ms" % (Time.get_ticks_msec() - _world_start_msec))
	# FP-55a / TR-09: a failed or crashed boot job hands back a synthesized {"ok": false, "lines": [...]} with no
	# session, grid or result; recover cleanly (like _on_start_new_game_done) instead of null-dereferencing.
	if not bool(out.get("ok", true)) or not (out.get("session", null) is GameSession):
		_on_world_boot_failed(out)
		return
	session = out.session
	_session_shut_down = false
	_hud_tip_cache_rev = -1
	_hud_portrait_realm_index = -2
	_hud_portrait_src = null
	_llm = out.get("llm", null) as LlmService
	if _llm != null:
		_llm.sync_language(_loc().active_locale())
	turn = TurnController.new(session)
	turn.loc = _loc()
	_autosave_seasons_since = 0
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	_dao_do_screen.way_effect_not_run = GameQuery.way_effect_not_run_map(session)
	var grid: ContinentGrid = out.get("grid", null) as ContinentGrid
	if grid != null and grid.errors.is_empty():
		_continent_grid = grid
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
	var boot_lines: Array = Array(Dictionary(out.get("result", {})).get("lines", [])).duplicate()
	if _open_perk_picker_if_pending(false):
		_pending_birth_chronicle = boot_lines
	elif not _open_way_glimpse_if_pending(false):
		_centre_summary(
			_t("ui.map.a_new_life"),
			_append_season_achievement_echo(boot_lines)
		)
	if shot != "":
		_shot_and_quit.call_deferred(shot)


## FP-55a: the boot "new_game" job failed (or its worker hit a script error). Automated / headless runs log and exit
## non-zero; interactive runs drop to the Title screen with the error on its status line instead of crashing.
func _on_world_boot_failed(out: Dictionary) -> void:
	var stray: Variant = out.get("session", null)
	if stray is GameSession:
		_shutdown_session_async(stray as GameSession)
	session = null
	var lines: Array = Array(out.get("lines", []))
	var msg: String = str(lines[0]) if not lines.is_empty() else _t("ui.map.could_not_start_a_new_game")
	printerr("World boot failed: " + msg)
	if _loading != null:
		_loading.visible = false
	if _is_test_run() or DisplayServer.get_name() == "headless" or _args.has("--quit-on-error"):
		if is_inside_tree():
			get_tree().quit(1)
		return
	var grid: ContinentGrid = out.get("grid", null) as ContinentGrid
	if grid == null and _continent_grid == null and gd != null:
		grid = ContinentGrid.from_continent(gd)
	if grid != null and grid.errors.is_empty() and _continent_grid == null:
		_continent_grid = grid
		_update_map_safe_margins()
		_map.setup(grid, _greybox(), float(_bubble_cfg().get("region_zoom", 4.0)))
	_z1.visible = false
	_set_zones_shown(false)
	_open_title_screen()
	_menu.show_status(msg)
	_sync_music_context()


# --- Layout ----------------------------------------------------------------------------------------------------------


func _anchor_z6(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	c.anchor_right = 0.33
	c.offset_left = 16
	c.offset_top = 80
	c.offset_bottom = -134
	add_child(c)


func _cfg_btn(
	parent: Control, b: Button, node_name: String, txt: String, min_sz: Vector2, on_press: Callable, tip: String
) -> void:
	b.name = node_name
	b.text = txt
	b.custom_minimum_size = min_sz
	b.pressed.connect(on_press)
	TooltipLayer.set_tip(b, tip)
	parent.add_child(b)


func _build_layout() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _greybox_theme()
	RenderingServer.set_default_clear_color(Color("#1C1510"))
	var table_bg := ColorRect.new()
	table_bg.name = "MapTableBackdrop"
	table_bg.color = Color("#1C1510")
	table_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	table_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(FullScreenHost.ROSEWOOD_TEX_PATH):
		var wood_tex: Texture2D = load(FullScreenHost.ROSEWOOD_TEX_PATH) as Texture2D
		if wood_tex != null:
			var grain := TextureRect.new()
			grain.name = "MapTableWoodGrain"
			grain.texture = wood_tex
			grain.stretch_mode = TextureRect.STRETCH_TILE
			grain.modulate = Color(0.28, 0.20, 0.14, 0.42)
			grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grain.set_anchors_preset(Control.PRESET_FULL_RECT)
			table_bg.add_child(grain)
	add_child(table_bg)
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.place_clicked.connect(_on_place_clicked)
	_map.province_clicked.connect(_open_province)
	_map.map_context_requested.connect(_on_map_context_requested)
	_map.bubble_pressed.connect(_on_bubble_pressed)
	_map.great_project_emblem_clicked.connect(_on_great_project_emblem_clicked)
	_map.great_project_tooltip_requested.connect(_on_map_tooltip_requested)
	_map.zoom_changed.connect(func(_r: bool): _refresh())
	_map.navigation_started.connect(
		func():
			_close_context_menu()
			if _tips != null and _tips.is_open() and not _tips.chain.is_locked():
				_tips.close_all()
	)
	add_child(_map)
	var desk_vignette := Control.new()
	desk_vignette.name = "MapTableVignette"
	desk_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_vignette.draw.connect(
		func():
			var sz: Vector2 = desk_vignette.size
			if sz.x < 64.0 or sz.y < 64.0:
				return
			var steps: int = 5
			var band: float = 4.0
			for i in steps:
				var a: float = (1.0 - float(i) / float(steps)) * 0.22
				var col := Color(0.09, 0.06, 0.04, a)
				var off: float = float(i) * band
				desk_vignette.draw_rect(Rect2(0.0, off, sz.x, band), col)
				desk_vignette.draw_rect(Rect2(0.0, sz.y - off - band, sz.x, band), col)
				desk_vignette.draw_rect(Rect2(off, 0.0, band, sz.y), col)
				desk_vignette.draw_rect(Rect2(sz.x - off - band, 0.0, band, sz.y), col)
			desk_vignette.draw_rect(Rect2(Vector2(2.0, 2.0), sz - Vector2(4.0, 4.0)), Color("#9E7C42", 0.35), false, 2.0)
	)
	add_child(desk_vignette)

	var full_backdrop_host := Control.new()
	full_backdrop_host.name = "FullScreenBackdropHost"
	full_backdrop_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	full_backdrop_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(full_backdrop_host)
	_full.backdrop_parent = full_backdrop_host

	# Z1 top bar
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
	var bar := _W.hbox(_z1, 6)
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 12
	bar.offset_right = -8
	_z1_boxes.add_theme_constant_override("separation", 6)
	var first := true
	for pair in [
		[_stones, _tip_stones],
		[_box_life, _tip_lifespan],
		[_box_cult, _tip_cultivation],
		[_box_power, _tip_power],
		[_box_renown, _tip_renown],
		[_box_sect, _tip_sect]
	]:
		var box: ResourceBox = pair[0]
		if not first:
			var dv := TextureRect.new()
			dv.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dividers.append(dv)
			_z1_boxes.add_child(dv)
			box.set_leading_divider(dv)
			if box == _box_sect:
				_sect_divider = dv
		first = false
		TooltipLayer.set_tip(box, pair[1])
		_z1_boxes.add_child(box)
	_box_power.set_collapse_when_empty(true)
	_box_renown.set_collapse_when_empty(true)
	for pair in [
		[_box_life, "character", "lifespan"],
		[_box_cult, "character", "cultivation"],
		[_box_renown, "character", "fate"],
		[_stones, "inventory", ""],
		[_box_power, "rankings", ""],
		[_box_sect, "sect", ""]
	]:
		var rb: ResourceBox = pair[0] as ResourceBox
		WindowUiHelpers.set_ui_audio_silent(rb)
		rb.pressed.connect(_open_window.bind(pair[1], "", pair[2], pair[0]))
	bar.add_child(_z1_boxes)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	_cartouche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cartouche.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_cartouche.custom_minimum_size = Vector2(170, 64)
	var date_row := _W.hbox(_cartouche, 6)
	date_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	date_row.offset_left = 22
	date_row.offset_right = -22
	date_row.offset_bottom = -8
	date_row.alignment = BoxContainer.ALIGNMENT_CENTER
	date_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_season_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_season_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_season_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_W.ctl(_season_icon, {"min": Vector2(28, 28), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	date_row.add_child(_season_icon)
	TooltipLayer.set_tip(_season, _tip_season)
	date_row.add_child(_season)
	bar.add_child(_cartouche)
	var cgap := Control.new()
	cgap.custom_minimum_size = Vector2(6, 0)
	cgap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(cgap)
	for t in [
		[_t("ui.map.wiki_f1_terms_traits_realms_elements_ties"), "wiki"],
		[_t("ui.map.game_menu_esc_save_load_settings_quit"), "menu"]
	]:
		var b := _make_topbar_icon_button(t[1], t[0])
		WindowUiHelpers.set_ui_audio_silent(b)
		if t[1] == "menu":
			b.pressed.connect(func(): _open_menu("menu", b))
			_menu_button = b
		else:
			b.pressed.connect(func(): _open_wiki(""))
			_wiki_button = b
		bar.add_child(b)
		if t[1] == "wiki":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(3, 0)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_child(gap)

	_alert_row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_alert_row.z_index = 35
	_alert_row.visible = false
	_alert_row.alert_activated.connect(_on_alert_activated)
	_alert_row.alert_snoozed.connect(_on_alert_snoozed)
	_alert_row.warning_alerts_appeared.connect(_on_alert_row_warning_appeared)
	add_child(_alert_row)

	var note := _W.lbl(
		null,
		_t("ui.map.dev_ratings_off") if _ratings_off() else "",
		10,
		Color(0.91, 0.84, 0.70, 0.82),
		false,
		&"",
		"GreyboxNote"
	)
	note.visible = _show_dev_hud() and note.text != ""
	note.clip_text = false
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_shadow_color", Color(0.06, 0.04, 0.02, 0.78))
	note.add_theme_constant_override("shadow_offset_x", 1)
	note.add_theme_constant_override("shadow_offset_y", 1)
	note.add_theme_stylebox_override(
		&"normal", _W.sb(Color(0.10, 0.06, 0.04, 0.72), Color(0.66, 0.52, 0.27, 0.44), 1, 3, 6.0, 2.0)
	)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note.offset_left = 16
	note.offset_right = 100
	note.offset_top = -145
	note.offset_bottom = -128
	add_child(note)

	# Z2 window buttons + Outliner signals
	var z2 := _W.grid(null, 1, 4, 4)
	z2.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	z2.offset_left = -236
	z2.offset_right = -16
	z2.offset_top = BAR_TOP + _bar_h + 18
	add_child(z2)
	_zones.append(z2)
	_sheet_button.text = _t("ui.map.character") + " (C)"
	WindowUiHelpers.set_ui_audio_silent(_sheet_button)
	_sheet_button.pressed.connect(_open_sheet)
	z2.add_child(_sheet_button)
	_win_buttons["character"] = _sheet_button
	_z2_box = z2
	_music_player.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_music_player.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_music_player.grow_vertical = Control.GROW_DIRECTION_END
	_music_player.layout_changed.connect(_on_music_player_layout_changed)
	add_child(_music_player)
	_zones.append(_music_player)
	_outliner.person_requested.connect(func(id: String): _open_person(id, _end_turn))
	_outliner.place_requested.connect(_on_outliner_place)
	_outliner.abode_requested.connect(func(): _open_full("abode"))
	_outliner.event_requested.connect(_show_event)
	_outliner.quest_requested.connect(func(id: String): _open_window("quests", id, "journal", _end_turn))
	_outliner.story_requested.connect(func(id: String): _open_window("quests", id, "stories", _end_turn))
	_outliner.companion_requested.connect(
		func(ckind: String, cid: String):
			_open_window("beasts", cid, "beasts" if ckind == "beast" else "insects", _end_turn)
	)
	_outliner.unpin_requested.connect(_on_pin.bind(false))
	_outliner.toggled.connect(
		func(on: bool):
			if _settings != null:
				_settings.set_value("outliner_open", on)
			_layout_right_rail.call_deferred()
	)

	# Z3 portrait cluster
	_z3.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_z3.offset_left = 16
	_z3.offset_bottom = -4
	_z3.offset_top = -126
	_z3.offset_right = 100
	_z3.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#2A1A12"), Color("#C9A25A"), 2, 4, 4.0, 4.0, 6, Color(0.05, 0.03, 0.02, 0.55))
	)
	add_child(_z3)
	_zones.append(_z3)
	var z3_col := _W.vbox(_z3, 2, "Z3PortraitCol")
	_portrait.custom_minimum_size = Vector2(76, 94)
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	TooltipLayer.set_tip(_portrait, _t("ui.map.your_character_click_to_open_the_sheet_c"))
	var face := _W.sb(Color("#1A100B"), Color("#8C6A36"), 1, 2, 2.0)
	var face_hover := _W.sb_dup(face, Color("#342116"), Color("#F6DC8A"), 2)
	_portrait.add_theme_stylebox_override(&"normal", face)
	_portrait.add_theme_stylebox_override(&"hover", face_hover)
	_portrait.add_theme_stylebox_override(&"focus", face_hover)
	_portrait.add_theme_stylebox_override(&"pressed", _W.sb_dup(face_hover, Color("#24150E")))
	WindowUiHelpers.set_ui_audio_silent(_portrait)
	_portrait.pressed.connect(_open_sheet_from.bind(_portrait))
	_hud_realm_crest_badge = _W.panel(
		_portrait,
		_W.sb(Color("#1A0F0A", 0.94), Illustrated.BRASS, 1, 14, 2.0, 2.0, 2, Color(0.03, 0.01, 0.01, 0.60)),
		"HudRealmCrestBadge"
	)
	_hud_realm_crest_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_realm_crest_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hud_realm_crest_badge.offset_right = 2.0
	_hud_realm_crest_badge.offset_bottom = 2.0
	_hud_realm_crest_badge.offset_left = -26.0
	_hud_realm_crest_badge.offset_top = -26.0
	_hud_realm_crest_badge.visible = false
	_hud_realm_crest = _W.tex_rect(
		_hud_realm_crest_badge,
		null,
		Vector2(24, 24),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"HudRealmCrestIcon"
	)
	_hud_realm_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	z3_col.add_child(_portrait)
	_portrait_name_ribbon = _W.panel(
		z3_col,
		_W.sb(Color("#1A0F0A", 0.96), Color("#B89149", 0.90), 1, 2, 4.0, 1.0),
		"PortraitNameRibbon",
		true
	)
	_portrait_name_ribbon.custom_minimum_size = Vector2(76, 18)
	_portrait_name_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_name_ribbon.visible = false
	_portrait_name_lbl = _W.lbl(
		_portrait_name_ribbon, "", 12, Color("#F5E7C4"), false, &"", "PortraitNameLabel", true
	)
	_portrait_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_name_lbl.clip_text = true
	_portrait_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_portrait_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Z4 map modes & zoom (1-row on wide viewports; wraps to 2 centered rows on compact viewports to stay clear of Z5)
	_z4.name = "Z4BottomToolbar"
	_z4.vertical = false
	_z4.alignment = BoxContainer.ALIGNMENT_CENTER
	_z4.anchor_left = 0.0
	_z4.anchor_right = 0.0
	_z4.anchor_top = 1.0
	_z4.anchor_bottom = 1.0
	_z4.offset_bottom = -16
	_z4.offset_top = -54
	_z4.add_theme_constant_override("separation", 4)
	add_child(_z4)
	_zones.append(_z4)
	_z4_modes_row.name = "Z4ModesRow"
	_z4_modes_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_z4_modes_row.add_theme_constant_override("separation", 4)
	_z4.add_child(_z4_modes_row)
	_z4_controls_row.name = "Z4ControlsRow"
	_z4_controls_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_z4_controls_row.add_theme_constant_override("separation", 4)
	_z4.add_child(_z4_controls_row)
	var modes := ButtonGroup.new()
	_mode_buttons = {}
	for m in [
		["Terrain", true, "", "win_places"],
		["War", true, MapView.MODE_DIPLO_WAR, "win_sect"],
		["Auctions", true, MapView.MODE_MARKET_AUCTIONS, "win_economy"],
		["Qi & Danger", true, MapView.MODE_QI_DANGER, "sym_qi"],
		["Development", true, "development", "prov_dev"],
		["Goods", true, "goods", "good:class_herb1"]
	]:
		var b := Button.new()
		b.text = _mode_button_label(str(m[2]), str(m[0]))
		b.name = "MapModeBtn_" + (str(m[2]) if str(m[2]) != "" else "terrain")
		b.toggle_mode = true
		b.button_pressed = m[0] == "Terrain"
		b.disabled = not m[1]
		b.visible = m[1] or _args.has("--show-unbuilt")
		_apply_z4_icon(b, str(m[3]), "win_economy" if str(m[2]) == "goods" else "")
		_style_z4_button(b, true, true)
		if m[1]:
			b.button_group = modes
			var mode: String = m[2]
			_mode_buttons[mode] = b
			_mode_btn_raw[mode] = str(m[0])
			b.pressed.connect(func(): _set_province_mode(mode))
		TooltipLayer.set_tip(b, _mode_tip_text(str(m[0])))
		_mode_btn_tips.append([b, str(m[0])])
		_z4_modes_row.add_child(b)
	_zoom_button.text = _t("ui.map.region_view")
	_apply_z4_icon(_zoom_button, "sym_travel")
	_style_z4_button(_zoom_button, false, true)
	TooltipLayer.set_tip(_zoom_button, _t("ui.map.zoom_in_around_you_to_see_what_you_can_do_ne"))
	_zoom_button.pressed.connect(_toggle_zoom)
	_z4_controls_row.add_child(_zoom_button)
	var z4_sep_wrap := MarginContainer.new()
	z4_sep_wrap.name = "Z4ModeZoomDivider"
	z4_sep_wrap.add_theme_constant_override("margin_left", 3)
	z4_sep_wrap.add_theme_constant_override("margin_right", 3)
	z4_sep_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	z4_sep_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var z4_sep := ColorRect.new()
	z4_sep.color = Color(Illustrated.BRASS, 0.55)
	z4_sep.custom_minimum_size = Vector2(2, 20)
	z4_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	z4_sep_wrap.add_child(z4_sep)
	_z4_controls_row.add_child(z4_sep_wrap)
	for zb in [
		["−", "out", func(): _map.zoom_by(1.0 / float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))), ""],
		["+", "in", func(): _map.zoom_by(float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))), ""],
		["", "fit", func(): _map.zoom_fit(), "res://assets/icons/ui/zoom_fit.png"]
	]:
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
		var z_tip: String = _zoom_ctrl_tip_text(str(zb[1]))
		b.accessibility_name = z_tip
		_style_z4_button(b, false)
		TooltipLayer.set_tip(b, z_tip)
		_zoom_ctrl_tips.append([b, str(zb[1])])
		b.pressed.connect(zb[2])
		_z4_controls_row.add_child(b)
	for tb in [
		[
			_borders_button,
			"ui.map.borders",
			true,
			"ui.map.region_and_province_borders_on_the_map_a_set",
			func(on: bool):
				if _settings != null:
					_settings.set_value("borders", on),
			"win_provinces"
		],
		[
			_names_button,
			"ui.map.names",
			false,
			"ui.map.show_every_village_s_name_on_the_map_off_a_v",
			func(on: bool): _map.set_all_names(on),
			"sym_scroll"
		]
	]:
		var b: Button = tb[0]
		b.text = _t(tb[1])
		b.toggle_mode = true
		b.button_pressed = tb[2]
		_apply_z4_icon(b, str(tb[5]))
		_style_z4_button(b, true)
		TooltipLayer.set_tip(b, _t(tb[3]))
		b.toggled.connect(tb[4])
		_z4_controls_row.add_child(b)

	# Bottom overlays above Z4: legend, toasts, onboarding hint, GP news banner
	for bc in [_mode_legend, _toast_stack, _hint_banner]:
		bc.anchor_left = 0.0
		bc.anchor_right = 0.0
		bc.anchor_top = 1.0
		bc.anchor_bottom = 1.0
	_mode_legend.name = "MapModeLegend"
	_mode_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_legend.visible = false
	_mode_legend.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#1F130C", 0.92), Color("#B68F48", 0.88), 1, 4, 10.0, 3.0, 4, Color(0.05, 0.03, 0.02, 0.48))
	)
	add_child(_mode_legend)
	_toast_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_stack.z_index = 45
	add_child(_toast_stack)
	_hint_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_banner.z_index = 44
	_hint_banner.visible = false
	_hint_banner.wiki_requested.connect(func(target: String): _open_wiki(target.trim_prefix("wiki:")))
	_hint_banner.hint_dismissed.connect(_on_hint_dismissed)
	add_child(_hint_banner)
	_build_gp_news_banner()

	# Z5 the season turn
	_z5.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_z5.offset_right = -16
	_z5.offset_bottom = -16
	_z5.offset_left = -336
	_z5.offset_top = -124
	_z5.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_z5.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_z5)
	_zones.append(_z5)
	var turn_box := _W.vbox(_z5, 6)
	var focus_row := _W.hbox(turn_box, 6, "Z5FocusRow")
	TooltipLayer.set_tip(_focus, _t("ui.map.season_focus_opens_the_focus_comparison"))
	_focus.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_focus.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_focus.pressed.connect(func(): _open_comparison(turn.focus, turn.destination_id))
	focus_row.add_child(_focus)
	_reminder_pip.name = "Z5ReminderPip"
	_reminder_pip.visible = false
	_reminder_pip.mouse_filter = Control.MOUSE_FILTER_STOP
	_reminder_pip.focus_mode = Control.FOCUS_ALL
	_reminder_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reminder_pip_sb_norm = _W.sb(
		Color("#331F12", 0.98), Color("#F0C96E"), 1, 11, 8.0, 3.0, 3, Color(0.04, 0.02, 0.01, 0.48)
	)
	_reminder_pip_sb_norm.border_width_bottom = 2
	_reminder_pip_sb_hov = _W.sb_dup(_reminder_pip_sb_norm, Color("#452A18", 0.98), Color("#FFF0BE"))
	_reminder_pip_sb_hov.border_width_bottom = 2
	_reminder_pip.add_theme_stylebox_override(&"panel", _reminder_pip_sb_norm)
	_reminder_pip.mouse_entered.connect(func(): _reminder_pip.add_theme_stylebox_override(&"panel", _reminder_pip_sb_hov))
	_reminder_pip.mouse_exited.connect(func(): _reminder_pip.add_theme_stylebox_override(&"panel", _reminder_pip_sb_norm))
	_reminder_pip.focus_entered.connect(func(): _reminder_pip.add_theme_stylebox_override(&"panel", _reminder_pip_sb_hov))
	_reminder_pip.focus_exited.connect(func(): _reminder_pip.add_theme_stylebox_override(&"panel", _reminder_pip_sb_norm))
	var pip_row := _W.hbox(_reminder_pip, 4, "Z5ReminderPipRow")
	pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pip_tex: Texture2D = UiSymbols.tex("sym_time")
	if pip_tex == null:
		pip_tex = UiSymbols.tex("status_star")
	if pip_tex != null:
		_reminder_pip_icon = _W.tex_rect(
			pip_row, pip_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Z5ReminderPipIcon"
		)
		_reminder_pip_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_reminder_pip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reminder_pip_lbl.name = "Z5ReminderPipLabel"
	_W.ctl(
		_reminder_pip_lbl,
		{"fs": 13, "fc": Color("#FFF4D4"), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	pip_row.add_child(_reminder_pip_lbl)
	focus_row.add_child(_reminder_pip)
	_end_turn.custom_minimum_size = Vector2(296, 48)
	_end_turn.theme_type_variation = &"CommitButton"
	_end_turn.pressed.connect(_try_end_turn)
	var et_center := CenterContainer.new()
	et_center.name = "EndTurnContentCenter"
	et_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	et_center.offset_left = 8.0
	et_center.offset_right = -8.0
	et_center.clip_contents = true
	et_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_turn.add_child(et_center)
	var et_row := _W.hbox(et_center, 8, "EndTurnContentRow")
	et_row.alignment = BoxContainer.ALIGNMENT_CENTER
	et_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_turn_icon_rect = _W.tex_rect(
		et_row, null, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "EndTurnSeasonIcon"
	)
	_end_turn_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_end_turn_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_turn_icon_rect.visible = false
	_end_turn_lbl = _W.lbl(et_row, "", 16, Color("#F6EFE0"), false, &"", "EndTurnLabel")
	_end_turn_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_end_turn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for sig in [_end_turn.mouse_entered, _end_turn.mouse_exited, _end_turn.focus_entered, _end_turn.focus_exited]:
		sig.connect(_sync_end_turn_visual)
	turn_box.add_child(_end_turn)
	# Transient status / error banner anchored cleanly 8px ABOVE Z5 so it never collides with End turn.
	_turn_note_panel.name = "Z5TurnNoteBanner"
	_turn_note_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_turn_note_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_turn_note_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_turn_note_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_note_panel.visible = false
	var note_sb := _W.sb(Color("#22140D", 0.96), Color("#D9B368", 0.92), 1, 5, 10.0, 6.0, 5, Color(0.05, 0.03, 0.02, 0.55))
	note_sb.border_width_left = 3
	_turn_note_panel.add_theme_stylebox_override(&"panel", note_sb)
	_turn_note.name = "Z5TurnNoteLabel"
	_turn_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(
		_turn_note,
		{"min": Vector2(296, 0), "fs": 12, "fc": Color("#F5E7C4"), "mf": Control.MOUSE_FILTER_IGNORE, "vis": false}
	)
	_turn_note_panel.add_child(_turn_note)
	add_child(_turn_note_panel)
	_z5.resized.connect(_layout_turn_note_banner)

	# Z5 Active Phù Bảo Sealing & Multi-Season Strips
	for st in [
		[
			_sealing_strip,
			"Z5SealingProgressStrip",
			_sealing_label,
			"Z5SealingLabel",
			14,
			_sealing_bar,
			"Z5SealingBar",
			16
		],
		[_multi_strip, "Z5MultiSeasonStrip", _multi_label, "Z5MultiLabel", 13, _multi_bar, "Z5MultiBar", 14]
	]:
		(st[0] as Control).name = st[1]
		(st[0] as Control).add_theme_constant_override("separation", 4)
		(st[0] as Control).visible = false
		turn_box.add_child(st[0])
		var sl: Label = st[2]
		sl.name = st[3]
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_W.ctl(sl, {"min": Vector2(296, 0), "fs": st[4], "fc": Color("#E8D9B5")})
		(st[0] as Control).add_child(sl)
		var sb_p: ProgressBar = st[5]
		sb_p.name = st[6]
		sb_p.custom_minimum_size = Vector2(296, st[7])
		(st[0] as Control).add_child(sb_p)
	var seal_btns := _W.hflow(_sealing_strip, 6, 4)
	_cfg_btn(
		seal_btns,
		_sealing_stop_btn,
		"Z5SealingStopBtn",
		_t("ui.map.stop_esc"),
		Vector2(88, 36),
		func():
			if session != null and not _busy():
				_sealing_auto_countdown = -1.0
				session.multi_latch_stop()
				_multi_stop_latched = true
				_refresh_turn_button(),
		_t("ui.map.latch_stop_so_sealing_pauses_at_the_next_sea")
	)
	_cfg_btn(
		seal_btns,
		_sealing_step_btn,
		"Z5SealingStepBtn",
		_t("ui.map.advance_season"),
		Vector2(120, 36),
		func():
			if session != null and not _busy():
				var sj_now: Variant = GameQuery.sealing_job(session)
				_on_window_action(
					"talismans",
					(
						"multi_continue"
						if (sj_now is Dictionary and bool((sj_now as Dictionary).get("paused", false)))
						else "multi_step"
					),
					[]
				),
		_t("ui.map.advance_one_season_of_the_active_talisman_tr")
	)
	_cfg_btn(
		seal_btns,
		_sealing_inspect_btn,
		"Z5SealingInspectBtn",
		_t("ui.map.inspect"),
		Vector2(84, 36),
		func(): _open_full("talismans", "tab:2|return:map"),
		_t("ui.map.open_the_talisman_workshop_seal_tab_to_inspe")
	)
	WindowUiHelpers.set_ui_audio_silent(_sealing_inspect_btn)
	_cfg_btn(
		seal_btns,
		_sealing_cancel_btn,
		"Z5SealingCancelBtn",
		_t("ui.map.cancel_sealing"),
		Vector2(120, 36),
		func():
			if session == null or _busy():
				return
			if not _sealing_cancel_armed:
				_sealing_cancel_armed = true
				_refresh_turn_button()
			else:
				_sealing_cancel_armed = false
				_on_window_action("talismans", "cancel_sealing_job", [{"enforce_look_only": true}]),
		_t("ui.map.confirm_in_place_cancels_the_active_sealing")
	)
	_multi_intervention_card = _W.panel(
		_multi_strip,
		_W.sb(Color("#2B1810", 0.96), Color("#D8A64B", 0.92), 1, 4, 8.0, 6.0),
		"Z5MultiInterventionCard"
	)
	_multi_intervention_card.visible = false
	var int_col := _W.vbox(_multi_intervention_card, 4, "Z5MultiInterventionCol", true)
	_multi_intervention_title = _W.wlbl(
		int_col, "", 13, Color("#F5D88B"), &"HeadingLabel", "Z5MultiInterventionTitle", true
	)
	_multi_intervention_body = _W.wlbl(
		int_col, "", 12, Color("#EFE2C6"), &"", "Z5MultiInterventionBody", true
	)
	var int_btns := _W.hflow(int_col, 6, 4, "Z5MultiInterventionActions")
	_multi_intervention_view_btn = Button.new()
	_cfg_btn(
		int_btns,
		_multi_intervention_view_btn,
		"Z5MultiInterventionViewBtn",
		_tf("ui.seclusion.action_view", "View"),
		Vector2(72, 30),
		_on_multi_intervention_view_pressed,
		_tf("ui.seclusion.action_view_tip", "Inspect the event or condition that paused seclusion.")
	)
	_multi_intervention_meditate_btn = Button.new()
	_cfg_btn(
		int_btns,
		_multi_intervention_meditate_btn,
		"Z5MultiInterventionMeditateBtn",
		_tf("ui.seclusion.action_meditate_now", "Meditate Now (Tĩnh Tâm)"),
		Vector2(168, 30),
		_on_multi_intervention_meditate_pressed,
		_tf("ui.seclusion.action_meditate_now_tip", "Spend 1 season in Tĩnh Tâm Điều Tức to quiet your Heart Demon (+0 Tu Vi).")
	)
	_multi_intervention_meditate_btn.visible = false
	_multi_intervention_end_btn = Button.new()
	_cfg_btn(
		int_btns,
		_multi_intervention_end_btn,
		"Z5MultiInterventionEndBtn",
		_tf("ui.seclusion.action_end_retreat", "End Retreat"),
		Vector2(98, 30),
		_end_multi_early,
		_t("ui.map.end_this_multi_season_run_now_and_view_the_s")
	)
	_multi_intervention_continue_btn = Button.new()
	_cfg_btn(
		int_btns,
		_multi_intervention_continue_btn,
		"Z5MultiInterventionContinueBtn",
		_tf("ui.seclusion.action_continue_anyway", "Continue Anyway"),
		Vector2(124, 30),
		_step_or_continue_multi,
		_t("ui.map.advance_or_resume_the_active_multi_season_se")
	)
	var multi_btns := _W.hflow(_multi_strip, 6, 4)
	_cfg_btn(
		multi_btns,
		_multi_stop_btn,
		"Z5MultiStopBtn",
		_t("ui.map.stop_esc"),
		Vector2(88, 34),
		_latch_multi_stop,
		_t("ui.map.latch_stop_so_seclusion_pauses_cleanly_at_th")
	)
	_cfg_btn(
		multi_btns,
		_multi_step_btn,
		"Z5MultiStepBtn",
		_t("ui.map.advance_season"),
		Vector2(116, 34),
		_step_or_continue_multi,
		_t("ui.map.advance_or_resume_the_active_multi_season_se")
	)
	_cfg_btn(
		multi_btns,
		_multi_end_btn,
		"Z5MultiEndBtn",
		_t("ui.map.end_seclusion"),
		Vector2(96, 34),
		_end_multi_early,
		_t("ui.map.end_this_multi_season_run_now_and_view_the_s")
	)

	# Z6 panels
	_anchor_z6(_panel)
	_province.mortals_per_unit = float(_greybox().get("mortals_per_unit", 1000.0))
	_anchor_z6(_win)
	_beasts_win = _BeastsWindowScene.instantiate() as GameWindow
	if _beasts_win == null:
		_beasts_win = _BeastsWindow.new()
	_market_win = MarketWindow.new()
	_barter_win = BarterWindow.new()
	_economy_win = EconomyWindow.new()
	for w_reg in [
		CharacterWindow.new(),
		InventoryWindow.new(),
		RelationshipsWindow.new(),
		RankingsWindow.new(),
		SectWindow.new(),
		_province,
		WikiWindow.new(),
		CodexWindow.new(),
		_QuestsWindow.new(),
		_NewsWindow.new(),
		_beasts_win,
		_market_win,
		_barter_win,
		_economy_win
	]:
		_win.register(w_reg)
	var char_w: CharacterWindow = _win.window("character") as CharacterWindow
	if char_w != null:
		char_w.sustain_reader = func() -> Dictionary:
			return {} if (_busy() or session == null) else GameQuery.combat_sustain_telemetry(session)
		char_w.benchmark_reader = func(samples: int) -> Dictionary:
			if _busy() or session == null:
				return {}
			_start_benchmark_job(samples, "character")
			return {"_async": true}
		char_w.breakthrough_quote_reader = func(opts: Dictionary = {}) -> Dictionary:
			return {} if (_busy() or session == null) else GameQuery.breakthrough_attempt_quote(session, opts)
	var sect_w: SectWindow = _win.window("sect") as SectWindow
	if sect_w != null:
		sect_w.tong_chu_steering_reader = func() -> Dictionary:
			return {} if (_busy() or session == null) else GameQuery.tong_chu_steering_view(session)
	var rank_w: RankingsWindow = _win.window("rankings") as RankingsWindow
	if rank_w != null:
		rank_w.sect_hegemony_reader = func() -> Dictionary:
			return {} if (_busy() or session == null) else GameQuery.sect_hegemony_rankings(session)
	var rel_w: RelationshipsWindow = _win.window("relationships") as RelationshipsWindow
	if rel_w != null:
		rel_w.giang_ho_social_reader = func(npc_id: String = "") -> Dictionary:
			return {} if (_busy() or session == null) else GameQuery.giang_ho_social_view(session, npc_id)
	var news_w: GameWindow = _win.window("news")
	if news_w != null:
		if news_w.has_signal("strategic_cta_requested"):
			news_w.connect("strategic_cta_requested", _on_news_strategic_cta)
		if news_w.has_signal("cards_rebuilt"):
			news_w.connect("cards_rebuilt", func(): _attach_news_gp_links.call_deferred())
		else:
			if news_w.has_signal("filter_selected"):
				news_w.connect("filter_selected", func(_fid: String): _attach_news_gp_links.call_deferred())
			if news_w.has_signal("page_changed"):
				news_w.connect("page_changed", func(_pg: int): _attach_news_gp_links.call_deferred())
	if _province.has_signal("open_abode_monument_requested"):
		_province.connect("open_abode_monument_requested", _jump_to_abode_monument)
	if _province.has_signal("great_project_camera_jump"):
		_province.connect("great_project_camera_jump", _on_great_project_camera_jump)
	if _province.has_signal("works_wing_toggled"):
		_province.connect("works_wing_toggled", func(_is_open: bool): _position_alert_row.call_deferred())
	if "synergy_feed_reader" in _beasts_win:
		_beasts_win.set(
			"synergy_feed_reader",
			func() -> Dictionary:
				return {} if (_busy() or session == null) else GameQuery.beast_synergy_and_feed_view(session)
		)
	_beasts_win.connect("material_picker_requested", _on_beasts_material_picker_requested)
	_beasts_win.connect("natal_decision_requested", _on_beasts_natal_decision_requested)
	_beasts_win.connect("pin_requested", _on_pin)
	_beasts_win.connect("toast_requested", _toast_or_note)
	_win.reader = _read_window
	_win.is_locked = _has_blocking_event
	_win.is_busy = _job_busy
	_win.action_requested.connect(_on_window_action)
	_win.setting_changed.connect(_on_window_setting_changed)
	_win.unknown_requested.connect(_on_unknown_window)
	_win.navigating_away.connect(_on_window_navigating_away)
	_win.shown.connect(_on_window_shown)
	_win.closed.connect(_on_window_closed)
	_win.visibility_changed.connect(_on_window_visibility)
	_win.resized.connect(func(): _position_alert_row.call_deferred())
	_panel.visibility_changed.connect(_on_panel_visibility)
	_panel.closed.connect(_hide_legacy_people_list)
	_panel.person_requested.connect(func(pid: String): _open_person(pid, _end_turn))
	_panel.practice_fight_requested.connect(_open_practice_fight)
	_panel.pin_toggled.connect(_on_pin)
	_panel.travel_requested.connect(_on_panel_travel_requested)
	_panel.action_requested.connect(_on_panel_action_requested)
	_panel.link_activated.connect(_on_panel_link_activated)
	_anchor_z6(_places)
	_places.visibility_changed.connect(func(): _position_alert_row.call_deferred())
	_places.place_selected.connect(_on_places_selected)
	_places.travel_requested.connect(func(id: String): _open_comparison(TurnController.FOCUS_TRAVEL, id))
	_places.travel_posture_changed.connect(_on_travel_posture_changed)
	_places.clue_corroborate_requested.connect(_on_clue_corroborate_requested)
	_places.clue_discard_requested.connect(_on_clue_discard_requested)
	_places.teleport_requested.connect(
		func(id: String):
			_places.close_panel()
			_on_window_action("places", "teleport", [id])
	)
	_places.blink_requested.connect(
		func(id: String):
			_places.close_panel()
			_on_window_action("places", "blink", [id])
	)
	_places.details_requested.connect(func(id: String): _open_place_details(id, _places_button))
	_places.action_requested.connect(
		func(kind: String):
			if kind == "search":
				_places.close_panel()
				_on_window_action("places", "search", [])
				return
			_on_bubble_pressed(kind, _here_id())
	)
	_places.great_project_requested.connect(_on_great_project_emblem_clicked)
	if _places.has_signal("session_action_requested"):
		_places.connect(
			"session_action_requested",
			func(act: String, act_args: Array): _on_window_action("places", act, act_args)
		)
	_places.closed.connect(func(): _refresh())

	# Right-click map context menu (above HUD and Z6 panels, below Z7 modals and TooltipLayer)
	_context_menu.option_selected.connect(_on_map_context_option)
	_context_menu.right_clicked_outside.connect(_on_map_context_right_clicked_outside)
	add_child(_context_menu)

	# Z7 centre windows over dim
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
	_z7_modal_holder = CenterContainer.new()
	_z7_modal_holder.name = "CompanionZ7ModalHolder"
	_z7_modal_holder.visible = false
	_z7_modal_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for z7c in [_centre, _comparison, _mat_picker, _perk_picker, _way_glimpse_modal, _z7_modal_holder]:
		centre_box.add_child(z7c)
		(z7c as Control).visibility_changed.connect(_position_alert_row)
		(z7c as Control).visibility_changed.connect(_update_hint_banner_visibility)
	_mat_picker.connect("committed", _on_material_picker_committed)
	_mat_picker.connect("cancelled", _on_material_picker_cancelled)
	_perk_picker.perk_confirmed.connect(_on_perk_confirmed)
	_perk_picker.menu_requested.connect(_open_modal_menu.bind(_perk_picker))
	_way_glimpse_modal.way_chosen.connect(_on_way_glimpse_chosen)
	if _way_glimpse_modal.has_signal("reroll_with_focus_requested"):
		_way_glimpse_modal.connect("reroll_with_focus_requested", _on_way_glimpse_reroll_requested)
	elif _way_glimpse_modal.has_signal("reroll_requested"):
		_way_glimpse_modal.connect("reroll_requested", _on_way_glimpse_reroll_requested)
	if _way_glimpse_modal.has_signal("glimpse_requested"):
		_way_glimpse_modal.connect("glimpse_requested", _on_way_glimpse_requested)
	_way_glimpse_modal.menu_requested.connect(_open_modal_menu.bind(_way_glimpse_modal))
	_comparison.confirmed.connect(_on_comparison_confirmed)
	_comparison.cancelled.connect(_on_comparison_closed)
	_comparison.utility_talisman_toggled.connect(_on_travel_talisman_toggled)
	_comparison.retreat_wake_pref_toggled.connect(_on_retreat_wake_pref_toggled)
	_centre.closed.connect(_on_centre_closed)
	_centre.option_chosen.connect(_on_option_chosen)
	_centre.mercy_chosen.connect(_on_mercy_chosen)
	_centre.modal_open_check = func() -> bool:
		return (
			_is_any_modal_open()
			or (_fight != null and _fight.visible)
			or (_full != null and _full.visible)
			or (_z7_modal_holder != null and _z7_modal_holder.visible)
			or (_mat_picker != null and _mat_picker.visible)
			or (_perk_picker != null and _perk_picker.visible)
			or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
			or (_debug_console != null and _debug_console.is_open())
			or (_tips != null and _tips.is_open())
		)

	# Branded Rosewood & Brass cold-boot loading splash (FP-55b)
	_loading.name = "LoadingCover"
	_loading.color = Color("#1A0F0A", 1.0)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_loading)
	var splash_center := CenterContainer.new()
	splash_center.name = "LoadingSplashCenter"
	splash_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	splash_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.add_child(splash_center)
	var splash_card := _W.panel(
		splash_center,
		_W.sb(Color("#24150E"), Illustrated.BRASS, 2, 6, 36.0, 26.0, 4, Color(0.04, 0.02, 0.01, 0.45)),
		"LoadingSplashCard"
	)
	splash_card.custom_minimum_size = Vector2(440.0, 0.0)
	splash_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var splash_col := _W.vbox(splash_card, 10, "LoadingSplashCol", true)
	splash_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var splash_title := _W.lbl(splash_col, "Vạn Đạo Trường Sinh", 30, Illustrated.BONE, false, &"", "LoadingSplashTitle")
	splash_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var splash_sub := _W.lbl(splash_col, "TEN THOUSAND DAOS", 13, Illustrated.BRASS, false, &"", "LoadingSplashSubtitle")
	splash_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	splash_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.rule(splash_col, Color(Illustrated.BRASS, 0.55), 2.0, "LoadingSplashRule")
	_loading_label.name = "LoadingStatusLabel"
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_loading_label.custom_minimum_size = Vector2(360.0, 0.0)
	_loading_label.add_theme_font_size_override("font_size", 17)
	_loading_label.add_theme_color_override("font_color", Color("#D8C7A0"))
	_loading_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_col.add_child(_loading_label)

	# Full screens
	_full.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full.offset_top = BAR_TOP + _bar_h + 20
	_full.offset_left = 16
	_full.offset_right = -16
	_full.offset_bottom = -16
	add_child(_full)
	_abode_screen = AbodeScreen.new()
	_abode_screen.manual_sow_evaluator = _evaluate_manual_sow
	_abode_screen.dual_furnace_quote_reader = func(r1: String, r2: String = "", n: int = 1) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.quote_dual_furnace_alchemy(session, r1, r2, n)
	_abode_screen.abode_extras_reader = func() -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.cave_abode_extras_view(session)
	_auction_screen = AuctionHouse.new()
	for fs_reg in [
		_abode_screen,
		_dao_do_screen,
		_tribulation_screen,
		_succession_screen,
		_refining_screen,
		_talisman_screen,
		_auction_screen
	]:
		_full.register(fs_reg)
	_refining_screen.preview_reader = func(cfg: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.refining_preview(session, cfg)
	_refining_screen.autofill_reader = func(cfg: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.refining_autofill(session, cfg)
	_refining_screen.build_delta_reader = func(change: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.build_delta(session, change)
	_refining_screen.reattune_quote_reader = func(item_id: String, opts: Dictionary = {}) -> Dictionary:
		if _busy() or session == null:
			return {}
		var cfg: Dictionary = opts.duplicate(true)
		cfg["op"] = "reattune_art"
		cfg["item_id"] = item_id
		return GameQuery.refining_preview(session, cfg)
	_refining_screen.back_requested.connect(_on_refining_back)
	_refining_screen.wiki_requested.connect(func(k: String): _open_wiki(k))
	_full.setting_changed.connect(_on_window_setting_changed)
	_talisman_screen.preview_reader = func(req: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.talisman_preview(session, req)
	_talisman_screen.seal_preview_reader = func(req: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.phu_bao_seal_preview(session, req)
	_talisman_screen.focus_selected.connect(_on_talisman_focus_selected)
	_talisman_screen.back_requested.connect(_on_talisman_back)
	_talisman_screen.wiki_requested.connect(func(k: String): _open_wiki(k))
	for act_pair in [[&"ui_open_refining", KEY_F], [&"ui_open_beasts", KEY_B], [&"ui_open_economy", KEY_E]]:
		if not InputMap.has_action(act_pair[0]):
			InputMap.add_action(act_pair[0])
			var ev_k := InputEventKey.new()
			ev_k.physical_keycode = act_pair[1]
			InputMap.action_add_event(act_pair[0], ev_k)
	_tribulation_screen.breakthrough_quote_reader = func(opts: Dictionary = {}) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.breakthrough_attempt_quote(session, opts)
	_tribulation_screen.confirm_cancelled.connect(_close_full)
	_tribulation_screen.watch_fight_requested.connect(_on_tribulation_watch_fight)
	_tribulation_screen.continue_requested.connect(_on_tribulation_continue)
	if _tribulation_screen.has_signal(&"final_outcome_revealed"):
		# FP-05: the final reveal of a step-by-step (or Reveal All) result moves music off the storm.
		_tribulation_screen.connect(&"final_outcome_revealed", func(_survived: bool): _sync_music_context())
	_dao_do_screen.node_reader = func(id: int, pending: Array) -> Dictionary:
		return {} if _busy() else GameQuery.dao_do_node(session, id, pending)
	_dao_do_screen.plan_summary_reader = func(pending: Array) -> Array:
		return [] if (_busy() or session == null) else GameQuery.dao_do_plan_summary(session, pending)
	_dao_do_screen.side_trees_reader = func() -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.side_trees(session)
	_dao_do_screen.ways_reader = func() -> Dictionary:
		if _busy() or session == null:
			return {}
		_dao_do_screen.way_effect_not_run = GameQuery.way_effect_not_run_map(session)
		return GameQuery.dao_ways(session)
	_dao_do_screen.mastery_reader = func(cid: int, pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary:
		return (
			{}
			if (_busy() or session == null)
			else GameQuery.dao_do_cluster_mastery(session, cid, pending_nodes, pending_masteries, _loc())
		)
	_dao_do_screen.build_delta_reader = func(pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary:
		return (
			{}
			if (_busy() or session == null)
			else GameQuery.build_delta(
				session, {"pending_nodes": pending_nodes, "pending_masteries": pending_masteries}
			)
		)
	_dao_do_screen.build_delta_change_reader = func(change: Dictionary) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.build_delta(session, change)
	_dao_do_screen.benchmark_reader = func(samples: int) -> Dictionary:
		if _busy() or session == null:
			return {}
		_start_benchmark_job(samples, "dao_do")
		return {"_async": true}
	_dao_do_screen.subtree_respec_reader = func(root_node_id: int) -> Dictionary:
		return {} if (_busy() or session == null) else GameQuery.preview_respec_subtree(session, root_node_id)
	_succession_screen.estate_preview_fn = func(
		heir_id: String, priority_item_ids: Array, opts: Dictionary
	) -> Dictionary:
		return (
			{}
			if (_busy() or session == null)
			else GameQuery.preview_heir_estate(session, heir_id, priority_item_ids, opts)
		)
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
	_full.visibility_changed.connect(_position_alert_row)
	_full.visibility_changed.connect(_update_hint_banner_visibility)
	_full.visibility_changed.connect(
		func():
			if not _full.visible and _z2_box != null and _z2_box.visible:
				_update_mode_legend(_active_map_mode)
	)
	if _full.has_signal("opened"):
		_full.connect(
			"opened",
			func(_kind: String, _subject: String):
				_audio.play_ui("window_open")
				_sync_toast_deferral()
				_sync_music_context()
		)
	if _full.has_signal("closed"):
		_full.connect(
			"closed",
			func(_kind: String):
				_audio.play_ui("window_close")
				_sync_toast_deferral()
				_sync_music_context()
		)
	add_child(_fight)
	# Keep onboarding hints clickable above workshop full screens & FightPrepOverlay (while staying below GameMenu/Tooltips).
	move_child(_hint_banner, _fight.get_index() + 1)
	move_child(_toast_stack, _hint_banner.get_index() + 1)
	_fight.visibility_changed.connect(_sync_toast_deferral)
	_fight.visibility_changed.connect(_sync_music_context)
	_fight.visibility_changed.connect(_position_alert_row)
	_fight.visibility_changed.connect(_update_hint_banner_visibility)
	_audio.name = "AudioManager"
	add_child(_audio)
	_fight.set_audio_manager(_audio)
	_fight.fight_prep_changed.connect(_on_fight_prep_changed)
	_fight.fight_prep_confirmed.connect(_on_fight_prep_confirmed)
	if _fight.has_signal(&"loadout_edit_requested"):
		_fight.connect(&"loadout_edit_requested", _on_fight_loadout_edit_requested)
	_prep_odds_debounce_timer = Timer.new()
	_prep_odds_debounce_timer.name = "WarRoomOddsDebounceTimer"
	_prep_odds_debounce_timer.one_shot = true
	_prep_odds_debounce_timer.wait_time = WAR_ROOM_ODDS_DEBOUNCE_SEC
	_prep_odds_debounce_timer.timeout.connect(_on_prep_odds_debounce_timeout)
	add_child(_prep_odds_debounce_timer)
	# FP-06: the win/loss sting lands on the verdict beat (FightScreen.fight_verdict_shown), not on window close where
	# it collided with window_close. The closed handler keeps the old sting only for a FightScreen without the signal.
	var has_verdict_signal: bool = _fight.has_signal(&"fight_verdict_shown")
	if has_verdict_signal:
		_fight.connect(&"fight_verdict_shown", _on_fight_verdict_shown)
	_fight.closed.connect(
		func():
			_cancel_prep_odds_debounce()
			_prep_toggle_queue.clear()
			_fight_prep_edits_in_flight = false
			_sync_fight_prep_pending_edits()
			var had_choice_prep: bool = _pending_prep_choice_index >= 0 or _pending_confirmed_prep_choice >= 0
			var had_action_prep: bool = not _pending_prep_action.is_empty() or not _pending_confirmed_prep_action.is_empty()
			if not had_choice_prep and not had_action_prep and not _fight_result_sfx_played:
				_fight_result_sfx_played = true
				if not has_verdict_signal and _audio != null and _active_fight_winner != "":
					if _active_fight_winner == "A":
						_audio.play_sfx("combat_win")
					elif _active_fight_winner == "B":
						_audio.play_sfx("combat_loss")
				_active_fight_winner = ""
			elif had_choice_prep or had_action_prep:
				_active_fight_winner = ""
			if had_choice_prep:
				_pending_prep_choice_index = -1
				_pending_confirmed_prep_choice = -1
				_event_preview_token += 1
				var cancel_ch := {"kind": "choice"}
				if _job.is_running() or _job_kind != "":
					_pending_fight_prep_cancel = cancel_ch
					return
				_complete_fight_prep_cancel(cancel_ch)
				return
			if had_action_prep:
				var canceled_act: Dictionary = (
					_pending_prep_action.duplicate(true)
					if not _pending_prep_action.is_empty()
					else _pending_confirmed_prep_action.duplicate(true)
				)
				_pending_prep_action.clear()
				_pending_confirmed_prep_action.clear()
				_prep_action_last_odds.clear()
				_prep_odds_preview_token += 1
				var cancel_act := {"kind": "action", "act": canceled_act}
				if _job.is_running() or _job_kind != "":
					_pending_fight_prep_cancel = cancel_act
					return
				_complete_fight_prep_cancel(cancel_act)
				return
			if not _pending_post_fight_choice.is_empty():
				var pending_ch: Dictionary = _pending_post_fight_choice.duplicate(true)
				_pending_post_fight_choice.clear()
				_finish_choice_after_fight(pending_ch)
				return
			if not _pending_post_fight_quest.is_empty():
				var pending_q: Dictionary = _pending_post_fight_quest.duplicate(true)
				_pending_post_fight_quest.clear()
				_refresh()
				if _needs_succession():
					_open_full("succession")
					return
				_centre_summary(
					_t("ui.map.outcome"), _append_season_achievement_echo(Array(pending_q.get("lines", [])))
				)
				return
			if not _pending_post_fight_interact.is_empty():
				var pending_i: Dictionary = _pending_post_fight_interact.duplicate(true)
				_pending_post_fight_interact.clear()
				_fight_person = ""
				_finish_interact_after_fight(
					Dictionary(pending_i.get("result", {})), str(pending_i.get("target", ""))
				)
				return
			if _return_to_tribulation:
				_return_to_tribulation = false
				if _full.visible and _tribulation_screen.visible:
					var fctl: Control = _tribulation_screen.first_focus()
					if fctl != null:
						_tribulation_screen.focus_later(fctl)
				_refresh()
				return
			if _fight_person != "" and _person_after_fight and not _person_open():
				_open_person(_fight_person, _end_turn)
			_fight_person = ""
			_refresh()
	)

	# Game menu modal + TooltipLayer
	_menu_dim.name = "MenuDim"
	_menu_dim.color = Color(0, 0, 0, 0.45)
	_menu_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_dim.visible = false
	add_child(_menu_dim)
	_menu.menu_dim = _menu_dim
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
	_menu.continue_latest_requested.connect(_on_title_continue_latest)
	_menu.codex_requested.connect(_on_title_codex)
	_menu.quit_requested.connect(_on_quit_requested)
	_menu.wiki_requested.connect(_on_menu_wiki)
	_menu.alert_kind_mute_changed.connect(_on_alert_kind_mute_changed)
	_menu.hints_reset_requested.connect(_on_hints_reset_requested)
	_fight.settings_requested.connect(func(): _open_menu("settings", null, true))
	_fight.formation_diagram_toggled.connect(
		func(shown: bool):
			if _settings != null and bool(_settings.value("fight_formation_diagram")) != shown:
				_settings.set_value("fight_formation_diagram", shown)
	)
	_fight.speed_changed.connect(
		func(sp: float):
			if _settings != null:
				var cur_sp: Variant = _settings.value("fight_speed")
				if not (cur_sp is float or cur_sp is int) or not is_equal_approx(float(cur_sp), sp):
					_settings.set_value("fight_speed", sp)
	)
	_fight.modal_open_check = func() -> bool:
		return _is_any_modal_open()
	_tips_canvas = TooltipLayer.host_in_canvas_layer(self, _tips)
	_tips.fallback_focus = func() -> Control: return _end_turn
	_tips.busy = _busy
	_tips.wiki_requested.connect(_open_wiki)
	_tips.tooltip_opened.connect(_on_tooltip_opened)
	_tips.tooltip_locked.connect(_on_tooltip_locked)
	_debug_console.z_index = 100
	var dbg_enabled: bool = (
		OS.is_debug_build()
		or _args.has("--debug-console")
		or OS.get_cmdline_args().has("--debug-console")
	)
	_debug_console.set_enabled(dbg_enabled)
	add_child(_debug_console)


func _is_any_modal_open() -> bool:
	return (
		(_debug_console != null and _debug_console.is_open())
		or (_menu != null and _menu.visible)
		or (_tips != null and _tips.is_open())
	)


func _open_modal_menu(modal: Control) -> void:
	var cur_f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	_open_menu("menu", cur_f if (cur_f != null and modal.is_ancestor_of(cur_f)) else _menu_button)


## The greybox look: Godot's defaults with opaque panels, so text always sits on a plate, never on the map
## (design/accessibility-requirements.md, text contrast). The real look comes from the art bible.
func _greybox_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox(&"panel", &"PanelContainer", _W.sb(Color(0.11, 0.12, 0.15, 1.0), Color(0.32, 0.34, 0.4), 1, 4, 8.0))
	return t


func _process_dim() -> void:
	var was_dim: bool = _dim.visible
	var mp_open: bool = _mat_picker != null and _mat_picker.visible
	var pp_open: bool = _perk_picker != null and _perk_picker.visible
	var wg_open: bool = _way_glimpse_modal != null and _way_glimpse_modal.visible
	var z7_open: bool = _z7_modal_holder != null and _z7_modal_holder.visible
	_dim.visible = (
		_centre.visible
		or _comparison.visible
		or mp_open
		or pp_open
		or wg_open
		or z7_open
		or _job_kind in ["choose", "mercy", "commit_perk", "way_pick_glimpse", "way_reroll_glimpse"]
	)
	if _dim.visible != was_dim:
		_position_alert_row()
		_update_hint_banner_visibility()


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
	_season.text = _t("ui.map.year", {"p0": _loc().fmt.season_name(int(clock.get("season", 0))), "p1": int(clock.year)})
	_cartouche.custom_minimum_size.x = maxf(170.0, _season.get_minimum_size().x + 94.0)
	_refresh_boxes(snap)
	if _portrait_name_lbl != null and _portrait_name_ribbon != null:
		var p_rec: Dictionary = GameQuery.player(session)
		var p_name: String = str(p_rec.get("name", "")).strip_edges()
		if p_name == "":
			p_name = str(snap.get("realm_label", "")).strip_edges()
		_portrait_name_lbl.text = p_name
		_portrait_name_ribbon.visible = p_name != ""
	_sync_full_header_resources(snap, clock)
	_refresh_guidance_hud(snap)
	var s_tex: Texture2D = _season_tex.get(int(clock.season))
	_season_icon.texture = s_tex
	_season_icon.visible = s_tex != null
	var et_tex: Texture2D = s_tex if s_tex != null else UiSymbols.tex("sym_time")
	_end_turn.icon = null
	if _end_turn_icon_rect != null:
		_end_turn_icon_rect.texture = et_tex
		_end_turn_icon_rect.visible = et_tex != null
	turn.set_focus_yield(int(GameQuery.season_focus_yield(session).get("pct", 100)))
	_refresh_focus()
	_refresh_outliner()
	_refresh_map(str(snap.location_id))
	_refresh_turn_button()
	_update_hint_banner_visibility()
	_position_music_player.call_deferred()


## Unified lifespan severity for HUD Z1 Lifespan Box (guidance-layer.md Rule 3, F4, AC-GL-11):
## consumes the exact same `session_advisor.json` thresholds as `Advisor.lifespan_severity()`.
static func lifespan_severity_for(age: float, lifespan_cap: float, advisor_cfg: Dictionary) -> String:
	return Advisor.lifespan_severity(age, lifespan_cap, advisor_cfg)


## Computes a Z1 resource-box seasonal delta, guarding unrated `-1 -> >= 0` power transitions
## so the Rating box shows an empty delta (`0.0`) rather than `+(R + 1)` (GL-B08a, AC-GL-10).
static func box_delta_for(key: String, before_val: float, after_val: float) -> float:
	return 0.0 if (key == "power" and (before_val < 0.0 or after_val < 0.0)) else (after_val - before_val)


func _refresh_boxes(snap: Dictionary) -> void:
	var cached_s: Variant = _hud_tip_cache_session_ref.get_ref() if _hud_tip_cache_session_ref != null else null
	var rev: int = session.get_state_revision() if session != null else -1
	var cache_hit: bool = session != null and cached_s == session and _hud_tip_cache_rev == rev
	var res: Dictionary = _hud_tip_cache_res if cache_hit else GameQuery.resources(session)
	var req: float = _hud_tip_cache_req if cache_hit else GameQuery.level_requirement(session)
	if session != null and not cache_hit:
		_hud_tip_cache_rev = -1
	var vals := {
		"stones": float(snap.linh_thach),
		"lifespan": float(snap.lifespan),
		"power": float(res.power),
		"contribution": float(res.contribution)
	}
	var idx: int = int(GameQuery.clock(session).index)
	var pid: String = str(GameQuery.player(session).id)
	if pid != _seen_player:
		_seen_player = pid
		_seen_index = idx
		_seen_values = {}
		_baseline = {}
	elif idx > _seen_index:
		_baseline = {}
		for k in vals:
			if _seen_values.has(k):
				_baseline[k] = box_delta_for(str(k), float(_seen_values[k]), float(vals[k]))
		_seen_index = idx
	_seen_values = vals
	var delta := func(key: String) -> float: return float(_baseline.get(key, 0.0))
	var compact: bool = _is_compact()
	_z1_boxes.add_theme_constant_override("separation", 3 if compact else 6)
	var w: float = float(
		_cfg.get("resource_box_width_compact" if compact else "resource_box_width", 112.0 if compact else 144.0)
	)
	for box: ResourceBox in [_stones, _box_life, _box_power, _box_renown, _box_sect]:
		box.set_compact(compact)
		box.set_width(w)
	if compact:
		_box_life.set_width(maxf(w, 124.0))
	_box_cult.set_compact(compact)
	_box_cult.set_width(
		(
			float(_cfg.get("cultivation_box_width_compact", 304.0))
			if compact
			else (float(_cfg.get("cultivation_box_factor", 2.25)) * w)
		)
	)
	var icon_only: bool = get_viewport_rect().size.x < float(_cfg.get("boxes_icon_below", 0))
	for box: ResourceBox in [_box_power, _box_renown]:
		box.set_icon_only(icon_only)
		if icon_only:
			box.set_width(float(_cfg.get("resource_box_icon_width", 48.0)))
	var loc_inst: Loc = _loc()
	var shown := func(dv: float, decimals: int = 0, suffix: String = "") -> String:
		return (
			HudReadouts.change_mark(dv, decimals, loc_inst)
			if compact
			else HudReadouts.change_text(dv, decimals, suffix, loc_inst)
		)
	var said := func(dv: float, decimals: int = 0) -> String:
		var t: String = HudReadouts.change_text(dv, decimals, "", loc_inst)
		return (
			""
			if t == ""
			else (
				", " + _t("ui.map.up_s_this_season" if dv > 0.0 else "ui.map.down_s_this_season", {"p0": t.substr(3)})
			)
		)
	var short := func(n: float) -> String: return HudReadouts.short_number(n, loc_inst)
	var d: float = delta.call("stones")
	_stones.show_value(
		HudReadouts.decompose_lt(float(snap.linh_thach), _stone_format(), false, true, "", false, loc_inst),
		shown.call(d),
		(
			_t("ui.hud.box.stones")
			+ " "
			+ HudReadouts.format_stones_tooltip(float(snap.linh_thach), "", loc_inst)
			+ said.call(d)
		)
	)
	d = delta.call("lifespan")
	var adv_cfg: Dictionary = (
		gd.file("session_advisor")
		if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor"))
		else {}
	)
	var life_sev: String = lifespan_severity_for(float(snap.age), float(snap.lifespan), adv_cfg)
	var warn: bool = life_sev != "none"
	var left: String = HudReadouts.years_left_text(float(snap.age), float(snap.lifespan), loc_inst)
	var life_disp: String = left
	if warn:
		life_disp = left + (" (!!)" if life_sev == "urgent" else " (!)")
	else:
		var left_word: String = _t("ui.abode.left")
		if left.ends_with(" y") and left_word != "" and left_word != "ui.abode.left":
			life_disp = left.substr(0, left.length() - 2) + "y " + left_word
		elif loc_inst != null and loc_inst.active_locale() == "zh_CN" and left_word != "" and left_word != "ui.abode.left":
			life_disp = "%s %s" % [left, left_word]
	_box_life.show_value(
		life_disp,
		shown.call(d, 0, " y"),
		(
			_t("ui.hud.box.lifespan")
			+ " "
			+ left
			+ said.call(d)
			+ ((", " + _t("ui.map.little_lifespan_left")) if warn else "")
		)
	)
	_box_life.set_warning(
		warn,
		Color.from_string(
			str(
				_cfg.get("theme", {}).get("palette", {}).get(
					"cinnabar_light" if life_sev == "urgent" else "amber_wood", ""
				)
			),
			Color(0.91, 0.54, 0.47) if life_sev == "urgent" else Color(0.88, 0.63, 0.25)
		)
	)
	var pct: String = HudReadouts.cultivation_text(float(snap.tu_vi), req)
	var rate_str: String = HudReadouts.change_text(0.0 if bool(res.held) else float(res.rate_pct), 1, "%", loc_inst)
	_box_cult.show_value(
		str(snap.realm_label) + "  " + pct,
		rate_str,
		(
			_t("ui.hud.box.cultivation")
			+ " %s, %s" % [str(snap.realm_label), pct]
			+ ((", " + _t("ui.map.up_a_season_here", {"p0": rate_str.substr(3)})) if rate_str != "" else "")
		)
	)
	_box_cult.bar.value = HudReadouts.cultivation_share(float(snap.tu_vi), req) * 100.0
	var hud_ridx: int = int(snap.get("realm_index", 0))
	if _hud_realm_crest != null and _hud_realm_crest_badge != null:
		var rtex: Texture2D = UiSymbols.realm_tex(hud_ridx)
		_hud_realm_crest.texture = rtex
		_hud_realm_crest_badge.visible = rtex != null
	_update_hud_portrait_realm_frame(hud_ridx)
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
		_box_sect.show_value(
			short.call(float(res.contribution)),
			shown.call(d),
			_t("ui.hud.box.sect") + " " + HudReadouts.stones_text(float(res.contribution), loc_inst) + said.call(d)
		)


func _apply_topbar(strong: Font) -> void:
	var tb: Dictionary = _cfg.get("topbar", {})
	_bar_h = float(_cfg.get("top_bar_height", 56))
	_z1.offset_bottom = BAR_TOP + _bar_h
	for p in [_panel, _places]:
		p.offset_top = BAR_TOP + _bar_h + 8
	var resolved_tb: Dictionary = UiThemeAssets.resolve_topbar_paths(tb)
	var tex := func(key: String) -> Texture2D:
		var path: String = str(resolved_tb.get(key, ""))
		if path == "":
			path = str(tb.get(key, ""))
		if path == "" or not ResourceLoader.exists(path):
			push_warning("top bar: missing %s (%s)" % [key, path])
			return null
		return load(path)
	_strip.texture = tex.call("strip")
	_cartouche.texture = tex.call("cartouche")
	_cartouche.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cartouche.stretch_mode = TextureRect.STRETCH_SCALE
	var divider: Texture2D = tex.call("divider")
	var socket: Texture2D = tex.call("socket")
	for dv: TextureRect in _dividers:
		dv.texture = divider
	var icon_px: float = float(_cfg.get("top_bar_icon", 32))
	var icons: Dictionary = tb.get("icons", {})
	var small_px: int = int(_cfg.get("theme", {}).get("sizes", {}).get("small", 14))
	for pair in [
		[_stones, "linh_thach"],
		[_box_life, "lifespan"],
		[_box_cult, "cultivation"],
		[_box_power, "rating"],
		[_box_renown, "renown"],
		[_box_sect, "sect"]
	]:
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
	_position_music_player.call_deferred()


func _is_compact() -> bool:
	var v: Vector2 = get_viewport_rect().size
	var below: Array = _cfg.get("compact_below", [1600, 900])
	return v.x < float(below[0]) or v.y < float(below[1])


func _refresh_focus() -> void:
	_focus.text = _t("ui.map.focus") + " " + turn.focus_label() + "  ▾"
	var f_tex: Texture2D = UiSymbols.tex(_focus_icon_id(turn.focus))
	_focus.icon = f_tex
	_focus.expand_icon = false
	_focus.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_focus.add_theme_constant_override(&"icon_max_width", 18)
	_focus.add_theme_constant_override(&"h_separation", 6)
	_zoom_button.text = _t("ui.map.continent_view" if _map.is_region_zoom() else "ui.map.region_view")
	var zoom_accent: Node = _zoom_button.get_node_or_null("ActiveAccentBar")
	if zoom_accent is Control:
		(zoom_accent as Control).queue_redraw()
	_layout_bottom_toolbar.call_deferred()


static func _focus_icon_id(focus_id: String) -> String:
	var f: String = focus_id.strip_edges().to_lower()
	match f:
		TurnController.FOCUS_CULTIVATE, TurnController.FOCUS_CLOSED_DOOR:
			return "cultivation"
		TurnController.FOCUS_RETREAT_UNTIL_RIPE:
			return "sym_herb"
		TurnController.FOCUS_EXPLORE:
			return "bubble_explore"
		TurnController.FOCUS_MISSION, "sect":
			return "bubble_sect"
		TurnController.FOCUS_TRAVEL:
			return "sym_travel"
		TurnController.FOCUS_DRAW_TALISMAN, "talisman":
			return "sym_talisman"
		"rest":
			return "lifespan"
		"alchemy":
			return "sym_alchemy"
		"forge", "refine", "refining", "craft":
			return "sym_forge"
		"work":
			return "bubble_work"
		_:
			return "cultivation"


static func _apply_z4_icon(b: Button, sym_id: String, fallback_id: String = "") -> void:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null and fallback_id != "":
		t = UiSymbols.tex(fallback_id)
	if t != null:
		b.icon = t
		b.expand_icon = false
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 16)
		b.add_theme_constant_override(&"h_separation", 4)


func _sync_full_header_resources(snap: Dictionary = {}, clock: Dictionary = {}) -> void:
	if _full == null or not _full.has_method("set_header_resources") or session == null or _busy():
		return
	var s_snap: Dictionary = snap if not snap.is_empty() else StateSnapshot.take(session)
	var s_clock: Dictionary = clock if not clock.is_empty() else GameQuery.clock(session)
	var stones_str: String = HudReadouts.decompose_lt(
		float(s_snap.get("linh_thach", 0.0)), _stone_format(), false, true, "", false, _loc()
	)
	var season_idx: int = int(s_clock.get("season", 0))
	var date_str: String = _t(
		"ui.map.year", {"p0": _loc().fmt.season_name(season_idx), "p1": int(s_clock.get("year", 1))}
	)
	_full.call("set_header_resources", stones_str, date_str, season_idx)


func _refresh_turn_button() -> void:
	if _is_ended_playthrough():
		_end_turn.text = _t("ui.map.life_ended")
		_end_turn.disabled = true
		_focus.disabled = true
		TooltipLayer.set_tip(_end_turn, _t("ui.map.this_life_has_ended_open_game_menu_for_new_g"))
		_set_turn_note(_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo"))
		_sync_end_turn_visual()
		return
	_end_turn.disabled = false
	_focus.disabled = false
	if session != null and not _busy() and session.has_pending_mercy() and not session.has_pending_event():
		_end_turn.text = _t("ui.map.mercy_waiting")
		TooltipLayer.set_tip(_end_turn, _t("ui.map.decide_whether_to_spare_or_kill_your_defeate"))
		_set_turn_note(turn.fallback_note)
		_sync_end_turn_visual()
		return
	_end_turn.text = turn.button_label()
	var g: Dictionary = turn.gate()
	TooltipLayer.set_tip(_end_turn, g.reason if not g.ok else _t("ui.map.end_the_season_enter"))
	_set_turn_note(turn.fallback_note)
	_sync_end_turn_visual()
	var rem_n: int = turn.reminder_count()
	_reminder_pip.visible = rem_n > 0 and not _is_ended_playthrough()
	if _reminder_pip.visible:
		_reminder_pip_lbl.text = "%d" % rem_n
		var rem_tip: Variant = turn.reminder_tooltip()
		TooltipLayer.set_tip(_reminder_pip, rem_tip)
		_reminder_pip.accessibility_name = _t("ui.map.label", {"p0": rem_n})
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
	var tot_s: int = maxi(1, int(sj.get("total_seasons", 2)))
	_sealing_strip.visible = true
	_sealing_label.text = (
		"Sealing Talisman Treasure: season %d of %d (%s)"
		% [int(sj.get("current_season_num", 1)), tot_s, str(sj.get("sealed_art_name", sj.get("sealed_art_id", "")))]
	)
	_sealing_bar.min_value = 0.0
	_sealing_bar.max_value = float(tot_s)
	_sealing_bar.value = float(int(sj.get("elapsed_seasons", 0)))
	var stop_latched: bool = bool(sj.get("stop_latched", false))
	_sealing_stop_btn.text = _t("ui.map.stop_latched" if stop_latched else "ui.map.stop_esc")
	_sealing_stop_btn.disabled = stop_latched
	_sealing_step_btn.text = _t("ui.map.continue_sealing" if bool(sj.get("paused", false)) else "ui.map.advance_season")
	_sealing_step_btn.disabled = not bool(sj.get("can_continue", false))
	_sealing_cancel_btn.text = _t("ui.map.confirm_cancel" if _sealing_cancel_armed else "ui.map.cancel_sealing")
	_sealing_cancel_btn.disabled = not bool(sj.get("can_cancel", false))


func _refresh_map(location_id: String) -> void:
	if _region_font != null:
		_map.set_regions(GameQuery.regions(session), _region_font)
		_regions_set = true
	var places: Array = []
	_known_cache = GameQuery.known_places(session)
	for p in _known_cache:
		places.append(
			{
				"id": str(p.id),
				"name": str(p.name),
				"tile": Vector2i(int(p.tile[0]), int(p.tile[1])),
				"kind": str(p.get("kind", "")),
				"rec": p
			}
		)
	var here: Dictionary = GameQuery.here(session)
	var tile: Vector2i = Vector2i(int(here.tile[0]), int(here.tile[1])) if here.has("tile") else Vector2i(-1, -1)
	_map.set_state(places, tile, location_id, turn.destination_id)
	_gp_map_overlay_cache = GameQuery.map_great_projects(session)
	_map.set_great_projects(_gp_map_overlay_cache)
	if _gp_prev_by_place.is_empty():
		_snapshot_gp_overlay_state(_gp_map_overlay_cache)
	if _news_seen_world_key == "":
		_refresh_news_unread_badge()
	_map.set_season(_season_shot if _season_shot >= 0 else int(GameQuery.clock(session).season))
	_sync_map_world_markers(places, tile)
	_maybe_trigger_map_ripples(location_id, tile)
	if turn != null and turn.destination_id != "" and turn.destination_id != location_id:
		_sync_travel_route_preview(turn.destination_id, _travel_safe_roads)
	elif not (_places != null and _places.visible and _places.selected_place_id() != ""):
		_clear_travel_route_preview()
	_map.set_bubbles(_bubbles(places, location_id, tile))
	_sync_map_blocked_rects()


## Collects live Sect War flashpoints (from `w_wars` via `GameQuery.diplo_war_lens`), active Evergreen World Cycle
## continental pins (Grand Auction, Beast Tide, Secret Realm, Sect Tournament), and Calamity / Tribulation sites via
## pure-peek GameQuery calls (zero direct WorldDB access) and forwards them to MapView (`T2-05`).
func _sync_map_world_markers(places: Array, player_tile: Vector2i) -> void:
	if session == null or _map == null:
		return
	var same_session: bool = _world_markers_session_ref != null and _world_markers_session_ref.get_ref() == session
	var rev: int = session.get_state_revision()
	if same_session and rev == _world_markers_rev:
		return
	_world_markers_session_ref = weakref(session)
	_world_markers_rev = rev

	var tile_by_place: Dictionary = {}
	var seat_by_sect: Dictionary = {}
	for p_v in places:
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		var pt: Variant = p.get("tile", null)
		if pid != "" and pt is Vector2i:
			var tv := Vector2(pt as Vector2i) + Vector2(0.5, 0.5)
			tile_by_place[pid] = tv
			var rec: Dictionary = Dictionary(p.get("rec", {}))
			var sk: String = str(rec.get("sect_id", rec.get("holder", "")))
			if sk != "" and (not seat_by_sect.has(sk) or str(p.get("kind", "")) == "great_seat"):
				seat_by_sect[sk] = tv

	var tile_by_region: Dictionary = {}
	for raw_rg in GameQuery.regions(session):
		if raw_rg is Dictionary:
			var rgd: Dictionary = raw_rg as Dictionary
			var rid_r: String = str(rgd.get("id", ""))
			var ctr: Array = Array(rgd.get("centre", []))
			if rid_r != "" and ctr.size() >= 2:
				tile_by_region[rid_r] = Vector2(float(ctr[0]) + 0.5, float(ctr[1]) + 0.5)

	var markers: Array = []
	var clock: Dictionary = GameQuery.clock(session)
	var cur_year: int = int(clock.get("year", 0))
	var cur_season: int = int(clock.get("season", 0))
	var cur_abs: int = cur_year * 4 + cur_season

	# Active Heavenly Tribulation at the player's current location.
	var trib: Dictionary = GameQuery.tribulation_preview(session)
	if bool(trib.get("active", false)) and player_tile.x >= 0 and player_tile.y >= 0:
		markers.append({
			"kind": "calamity",
			"tile": Vector2(player_tile) + Vector2(0.5, 0.5),
			"id": "tribulation:player",
			"intensity": 1.15,
		})

	# Live Sect Wars directly from `w_wars` via pure-peek `GameQuery.diplo_war_lens` (no 4-season news decay!).
	var diplo_d: Dictionary = GameQuery.diplo_war_lens(session)
	for raw_hq in Array(diplo_d.get("belligerent_hqs", [])):
		if not (raw_hq is Dictionary):
			continue
		var hq_d: Dictionary = raw_hq as Dictionary
		var hq_t: Array = Array(hq_d.get("tile", []))
		if hq_t.size() >= 2:
			markers.append({
				"kind": "sect_war",
				"tile": Vector2(float(hq_t[0]) + 0.5, float(hq_t[1]) + 0.5),
				"id": "war_hq:" + str(hq_d.get("sect_id", hq_d.get("hq_place_id", ""))),
				"intensity": 1.08,
			})
	var sv: Dictionary = GameQuery.sect(session)
	if bool(sv.get("at_war", false)) and sv.get("sect", null) is Dictionary:
		var seat_d: Dictionary = Dictionary((sv["sect"] as Dictionary).get("seat", {}))
		var seat_pid: String = str(seat_d.get("id", ""))
		if seat_pid != "" and tile_by_place.has(seat_pid):
			markers.append({
				"kind": "sect_war",
				"tile": tile_by_place[seat_pid],
				"id": "war_seat:" + seat_pid,
				"intensity": 1.15,
			})

	# Active Evergreen World Cycle continental pins (Grand Auction, Beast Tide, Secret Realm, Sect Tournament).
	for raw_cy in GameQuery.active_evergreen_cycles(session):
		if not (raw_cy is Dictionary):
			continue
		var cy: Dictionary = raw_cy as Dictionary
		var cy_id: String = str(cy.get("cycle_id", "")).strip_edges().to_lower()
		var cy_kind: String = str(cy.get("kind", cy.get("subkind", cy.get("gathering_kind", "")))).strip_edges().to_lower()
		var pin_kind: String = ""
		if cy_id == "beast_tide" or cy_kind.contains("beast_tide") or cy_kind.contains("demonic"):
			pin_kind = "beast_tide"
		elif cy_id == "secret_realm" or cy_kind.contains("secret_realm"):
			pin_kind = "secret_realm"
		elif cy_id == "grand_gathering":
			if cy_kind == "grand_auction" or cy_kind.contains("auction"):
				pin_kind = "grand_auction"
			elif cy_kind.contains("tournament") or str(cy.get("host_sect_id", "")) != "":
				pin_kind = "sect_tournament"
			else:
				pin_kind = "grand_auction"
		elif cy_kind.contains("auction"):
			pin_kind = "grand_auction"
		elif cy_kind.contains("tournament"):
			pin_kind = "sect_tournament"
		if pin_kind == "":
			continue
		var cy_pos := Vector2(-1.0, -1.0)
		var cy_pid: String = str(cy.get("place_id", ""))
		var cy_rid: String = str(cy.get("region_id", ""))
		var cy_sid: String = str(cy.get("host_sect_id", cy.get("sect_id", "")))
		if cy_pid != "" and tile_by_place.has(cy_pid):
			cy_pos = tile_by_place[cy_pid] as Vector2
		elif cy_sid != "" and seat_by_sect.has(cy_sid):
			cy_pos = seat_by_sect[cy_sid] as Vector2
		elif cy_rid != "" and tile_by_region.has(cy_rid):
			cy_pos = tile_by_region[cy_rid] as Vector2
		if cy_pos.x >= 0.0:
			markers.append({
				"kind": pin_kind,
				"tile": cy_pos,
				"id": "evergreen:%s:%s" % [pin_kind, str(cy.get("id", cy_pid if cy_pid != "" else cy_rid))],
				"intensity": 1.12,
			})

	# Recent world news for non-Evergreen province Calamities (last 4 seasons).
	var news_list: Array = Array(GameQuery.event_news(session, 40).get("news", []))
	for raw_ev in news_list:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var ev_abs: int = int(ev.get("year", cur_year)) * 4 + int(ev.get("season", cur_season))
		if cur_abs - ev_abs > 4:
			continue
		var etype: String = str(ev.get("type", "")).to_lower()
		var is_calamity: bool = (
			etype.contains("calamity")
			or etype.contains("plague")
			or etype.contains("drought")
			or etype.contains("quake")
			or etype.contains("demon_tide")
			or etype.contains("blight")
		)
		if is_calamity:
			var cpos: Vector2 = _resolve_event_tile(ev, tile_by_place, seat_by_sect)
			if cpos.x >= 0.0:
				markers.append({
					"kind": "calamity",
					"tile": cpos,
					"id": "cal:" + str(ev.get("id", etype)),
					"intensity": 1.0,
				})
	_map.set_world_state_markers(markers)


func _resolve_event_tile(ev: Dictionary, tile_by_place: Dictionary, seat_by_sect: Dictionary) -> Vector2:
	for p_id in Array(ev.get("places", [])):
		var ps: String = str(p_id)
		if tile_by_place.has(ps):
			return tile_by_place[ps] as Vector2
	var data: Dictionary = Dictionary(ev.get("data", {}))
	for k in ["place_id", "place", "target_place"]:
		var ps: String = str(data.get(k, ""))
		if ps != "" and tile_by_place.has(ps):
			return tile_by_place[ps] as Vector2
	for s_id in Array(ev.get("sects", [])):
		var ss: String = str(s_id)
		if seat_by_sect.has(ss):
			return seat_by_sect[ss] as Vector2
	return Vector2(-1.0, -1.0)


## Fires soft sumi-e ink + golden-jade map ripples when the player arrives at a new location or settles a new season
## within the same playthrough (guarded so initial load / save reload / succession never emit false ripples).
## Smooth-glides camera to the new tile on arrival/teleport/blink and throttles retreat ripples to max ~2 Hz (`T1-05`).
func _maybe_trigger_map_ripples(location_id: String, tile: Vector2i) -> void:
	if session == null or _map == null:
		return
	var same_session: bool = _last_ripple_session_ref != null and _last_ripple_session_ref.get_ref() == session
	var pid: String = str(GameQuery.player(session).get("id", ""))
	var season_idx: int = int(GameQuery.clock(session).get("index", -1))
	if not same_session or pid != _last_ripple_player:
		_last_ripple_session_ref = weakref(session)
		_last_ripple_player = pid
		_last_ripple_location = location_id
		_last_ripple_season_idx = season_idx
		return
	var valid_tile: bool = tile.x >= 0 and tile.y >= 0
	var world_pos := Vector2(tile) + Vector2(0.5, 0.5)
	if valid_tile and location_id != "" and _last_ripple_location != "" and location_id != _last_ripple_location:
		_map.trigger_travel_ripple(world_pos)
		_map.pan_to_tile(tile)
	if valid_tile and _last_ripple_season_idx >= 0 and season_idx > _last_ripple_season_idx:
		var now_ms: int = Time.get_ticks_msec()
		if (not _multi_active) or (now_ms - _last_season_ripple_msec >= RETREAT_RIPPLE_MIN_INTERVAL_MS):
			_last_season_ripple_msec = now_ms
			_map.trigger_season_ripple(world_pos)
	_last_ripple_location = location_id
	_last_ripple_season_idx = season_idx


## Recenters the map camera smoothly on the player's current location tile (`KEY_HOME`, `T1-05`).
func recenter_camera_on_player() -> bool:
	if session == null or _map == null:
		return false
	var here: Dictionary = GameQuery.here(session)
	if here.has("tile") and here.tile is Array and (here.tile as Array).size() >= 2:
		var t_arr: Array = here.tile as Array
		_map.centre_on(Vector2i(int(t_arr[0]), int(t_arr[1])))
		return true
	return false


## Pushes current visible HUD and Z6 panel screen rectangles to MapView so map bubbles and place nameplates clear them.
func _sync_map_blocked_rects() -> void:
	if not is_inside_tree() or _map == null:
		return
	var rects: Array = []
	for z in _zones + [_alert_row, get_node_or_null("GreyboxNote"), _mode_legend, _win, _panel, _places]:
		if z is Control and (z as Control).visible:
			rects.append((z as Control).get_global_rect())
	_map.set_blocked_rects(rects)


## The --relationships-fixture view: the first people of the world (real records, so real portraits) with one sample
## tie each of the main kinds, and three met with no tie. Display only; nothing in the world changes.
func _relationships_fixture() -> Dictionary:
	var kinds: Array = [
		["pinned", {"kind": "master", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
		["pinned", {"kind": "ket_nghia", "strength": -1, "band": "", "direction": "", "inherited": false, "cause": ""}],
		[
			"feud",
			{
				"kind": "feud",
				"strength": -1,
				"band": "",
				"direction": "toward_you",
				"inherited": true,
				"cause": "your master killed his brother"
			}
		],
		[
			"soft",
			{
				"kind": "friend",
				"strength": 52,
				"band": "firm",
				"direction": "",
				"inherited": false,
				"cause": "shared a road"
			}
		],
		[
			"soft",
			{
				"kind": "enmity",
				"strength": 20,
				"band": "faint",
				"direction": "toward_them",
				"inherited": false,
				"cause": "a slight at the market"
			}
		],
		[
			"soft",
			{
				"kind": "debt",
				"strength": 70,
				"band": "deep",
				"direction": "you_owe",
				"inherited": false,
				"cause": "saved your life"
			}
		]
	]
	var ties: Array = []
	var met: Array = []
	var ids: Array = []
	var n_ties: int = 24 if _args.has("--crowded") else kinds.size()
	var n_met: int = 12 if _args.has("--crowded") else 3
	for pl in [{"id": _here_id()}] + GameQuery.known_places(session):
		for rec in GameQuery.people_at(session, str(pl.id)):
			if not ids.has(str(rec.id)):
				ids.append(str(rec.id))
		if ids.size() >= n_ties + n_met:
			break
	var atts: Array = [62, 80, -70, 41, -25, 15, 5, 0, -8, 33, -45, 90, 12, -12]
	for pid in ids.slice(0, n_ties + n_met):
		var pv: Dictionary = GameQuery.person(session, str(pid))
		var att: int = atts[(ties.size() + met.size()) % atts.size()]
		var bw: String = GameQuery.attitude_band(gd, att)
		if ties.size() < n_ties:
			var k: Array = kinds[ties.size() % kinds.size()]
			ties.append(
				{
					"partner_id": str(pid),
					"partner": str(pv.name),
					"alive": true,
					"realm": str(pv.realm_label),
					"place": str(pv.place),
					"attitude": att,
					"band_word": bw,
					"sect": str(pv.sect),
					"portrait": pv.portrait,
					"kinds": [k[1]],
					"group": k[0],
					"favour": "",
					"strength": maxi(0, int(k[1].strength))
				}
			)
		else:
			met.append(
				{
					"id": str(pid),
					"name": str(pv.name),
					"realm": str(pv.realm_label),
					"place": str(pv.place),
					"attitude": att,
					"band_word": bw,
					"alive": true,
					"sect": str(pv.sect),
					"portrait": pv.portrait
				}
			)
	var soft: int = ties.filter(func(t): return str(t.group) == "soft").size()
	return {
		"cap": 16,
		"held": ties.size(),
		"outside_cap": maxi(0, ties.size() - 16),
		"soft_used": soft,
		"soft_limit": 14,
		"room": maxi(0, 14 - soft),
		"next_evict": {},
		"ties": ties,
		"met": met
	}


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
	var raw_ladder: Array = Array(
		gd.world_gen().get("sects", {}).get("rank_ladder", ["outer", "inner", "core", "elder", "head"])
	)
	var cur_rank: String = str(raw_ladder[1]) if raw_ladder.size() > 1 else str(raw_ladder[0])
	var nxt_rank: String = str(raw_ladder[2]) if raw_ladder.size() > 2 else ""
	var ladder: Array = []
	for r in raw_ladder:
		ladder.append({"rank": str(r), "name": str(rnames.get(str(r), str(r))), "current": str(r) == cur_rank})
	var pgate: Dictionary = Dictionary(mcfg.get("promotion", {})).get(nxt_rank, {})
	var need_realm: String = str(gd.realm(int(pgate.get("realm", 1))).get("name", "Trúc Cơ"))
	var need_contrib: int = int(pgate.get("contribution", 600))
	var need_standing: int = int(float(pgate.get("standing", 25)))
	var cur_contrib: int = maxi(120, int(need_contrib * 0.7))
	var cur_standing: int = maxi(30, need_standing + 12)
	var hostile_th: float = float(mcfg.get("hostile_threshold", -30))
	var others: Array = []
	var other_vals: Array = [28.0, -36.0]
	for g in greats:
		if str(g.get("id", "")) == chosen_id:
			continue
		var st_v: float = float(other_vals[others.size()])
		others.append(
			{
				"id": str(g.get("id", "")),
				"name": str(g.get("name", "")),
				"standing": st_v,
				"hostile": st_v <= hostile_th
			}
		)
		if others.size() >= other_vals.size():
			break
	var teach: Array = Array(chosen.get("teaching", []))
	for i in teach.size():
		var item: Dictionary = Dictionary(teach[i])
		item["known"] = i == 0
		item["ok"] = i == 1
		item["reason"] = "" if i < 2 else _t("ui.map.requires_rank", {"p0": str(item.get("rank_name", ""))})
		teach[i] = item
	(
		chosen
		. merge(
			{
				"mode": "member",
				"in_sect": true,
				"join": {},
				"great": [],
				"ladder": ladder,
				"others": others,
				"teaching": teach,
				"you":
				{
					"rank": cur_rank,
					"rank_name": str(rnames.get(cur_rank, cur_rank)),
					"contribution": cur_contrib,
					"standing": cur_standing,
					"hostile": false
				},
				"next":
				{
					"rank": nxt_rank,
					"rank_name": str(rnames.get(nxt_rank, nxt_rank)) if nxt_rank != "" else "",
					"top": nxt_rank == "",
					"reachable": nxt_rank != "",
					"cost": need_contrib,
					"missing": [_t("ui.map.needs_contribution_have", {"p0": need_contrib, "p1": cur_contrib})],
					"gate":
					[
						{"label": "realm", "have": need_realm, "need": need_realm, "met": true},
						{"label": "contribution", "have": cur_contrib, "need": need_contrib, "met": false},
						{"label": "standing", "have": cur_standing, "need": need_standing, "met": true}
					]
				},
				"leave_preview":
				{
					"standing_now": float(cur_standing),
					"desert_standing": hostile_th,
					"desert_hostile": true,
					"hostile_threshold": hostile_th
				},
			},
			true
		)
	)
	return chosen


func _ensure_hud_portrait_aperture(ap: Vector4) -> TextureRect:
	if _portrait == null:
		return null
	var orphan_bg: Node = _portrait.get_node_or_null("HudPortraitApertureBg")
	if orphan_bg != null:
		_portrait.remove_child(orphan_bg)
		orphan_bg.queue_free()
	var ap_clip: Control = _portrait.get_node_or_null("HudPortraitApertureClip") as Control
	if ap_clip == null:
		ap_clip = Control.new()
		ap_clip.name = "HudPortraitApertureClip"
		ap_clip.clip_contents = true
		ap_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ap_clip.custom_minimum_size = Vector2.ZERO
		_portrait.add_child(ap_clip)
	ap_clip.anchor_left = ap.x
	ap_clip.anchor_top = ap.y
	ap_clip.anchor_right = ap.z
	ap_clip.anchor_bottom = ap.w
	ap_clip.offset_left = 0.0
	ap_clip.offset_top = 0.0
	ap_clip.offset_right = 0.0
	ap_clip.offset_bottom = 0.0
	var ap_bg: ColorRect = ap_clip.get_node_or_null("HudPortraitApertureBg") as ColorRect
	if ap_bg == null:
		ap_bg = ColorRect.new()
		ap_bg.name = "HudPortraitApertureBg"
		ap_bg.color = Color("#1A110B")
		ap_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ap_bg.custom_minimum_size = Vector2.ZERO
		ap_clip.add_child(ap_bg)
		ap_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ap_bg.offset_left = 0.0
		ap_bg.offset_top = 0.0
		ap_bg.offset_right = 0.0
		ap_bg.offset_bottom = 0.0
	ap_clip.move_child(ap_bg, 0)
	var art: TextureRect = ap_clip.get_node_or_null("HudPortraitArt") as TextureRect
	if art == null:
		art = TextureRect.new()
		art.name = "HudPortraitArt"
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.custom_minimum_size = Vector2.ZERO
		ap_clip.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_left = 0.0
		art.offset_top = 0.0
		art.offset_right = 0.0
		art.offset_bottom = 0.0
	ap_clip.move_child(art, ap_clip.get_child_count() - 1)
	_portrait.move_child(ap_clip, 0)
	var ov: Control = _portrait.get_node_or_null("PortraitHeroFrameOverlay") as Control
	if ov != null:
		_portrait.move_child(ov, _portrait.get_child_count() - 1)
	if _hud_realm_crest_badge != null and _hud_realm_crest_badge.get_parent() == _portrait:
		_portrait.move_child(_hud_realm_crest_badge, _portrait.get_child_count() - 1)
	return art


func _ensure_hud_portrait_btn_styles() -> void:
	if _hud_btn_face == null:
		_hud_btn_face = _W.sb(Color(0.0, 0.0, 0.0, 0.0), Color.TRANSPARENT, 0, 2, 0.0)
		_hud_btn_hover = _W.sb_dup(_hud_btn_face, Color(0.20, 0.13, 0.09, 0.35), Color("#F6DC8A", 0.85), 2)
		_hud_btn_pressed = _W.sb_dup(_hud_btn_face, Color(0.14, 0.08, 0.05, 0.45), Color("#C9A25A", 0.85), 1)


func _update_hud_portrait_realm_frame(realm_index: int, ensure_aperture: bool = true) -> void:
	if _portrait == null:
		return
	var ov: Node = _portrait.get_node_or_null("PortraitHeroFrameOverlay")
	if realm_index == _hud_portrait_realm_index and ov != null:
		return
	_hud_portrait_realm_index = realm_index
	Illustrated.attach_realm_portrait_frame(_portrait, realm_index)
	_ensure_hud_portrait_btn_styles()
	_portrait.add_theme_stylebox_override(&"normal", _hud_btn_face)
	_portrait.add_theme_stylebox_override(&"hover", _hud_btn_hover)
	_portrait.add_theme_stylebox_override(&"focus", _hud_btn_hover)
	_portrait.add_theme_stylebox_override(&"pressed", _hud_btn_pressed)
	_portrait.icon = null
	if ensure_aperture:
		_ensure_hud_portrait_aperture(Illustrated.realm_frame_aperture(realm_index))


func _set_hud_portrait(f: Dictionary, realm_index: int = -1) -> void:
	var t: Texture2D = PortraitPicker.texture_for(f)
	var is_placeholder: bool = false
	if t == null:
		t = PlaceholderArt.texture()
		is_placeholder = true
		TooltipLayer.set_tip(_portrait, _t("ui.map.placeholder") + " · " + _t("ui.map.no_portrait_yet"))
	else:
		is_placeholder = PlaceholderArt.is_placeholder(t)
		if is_placeholder:
			TooltipLayer.set_tip(_portrait, _t("ui.map.placeholder") + " · " + _t("ui.map.no_portrait_yet"))
		else:
			TooltipLayer.set_tip(_portrait, _t("ui.map.your_character_click_to_open_the_sheet_c"))
	var ridx: int = realm_index if realm_index >= 0 else int(f.get("realm", f.get("realm_index", -1)))
	var frame_dirty: bool = ridx >= 0 and (
		ridx != _hud_portrait_realm_index or _portrait.get_node_or_null("PortraitHeroFrameOverlay") == null
	)
	if ridx >= 0:
		_update_hud_portrait_realm_frame(ridx, false)
	var ap_clip: Control = _portrait.get_node_or_null("HudPortraitApertureClip") as Control
	var art: TextureRect = ap_clip.get_node_or_null("HudPortraitArt") as TextureRect if ap_clip != null else null
	if art == null or frame_dirty:
		var ap: Vector4 = Illustrated.realm_frame_aperture(ridx)
		art = _ensure_hud_portrait_aperture(ap)
	_portrait.icon = null
	if art != null and (t != _hud_portrait_src or art.texture == null):
		_hud_portrait_src = t
		if is_placeholder:
			art.texture = t
			art.stretch_mode = TextureRect.STRETCH_TILE
		else:
			art.texture = Illustrated.top_crop_square(t) if t.get_height() > t.get_width() else t
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func _bubbles(places: Array, here_id: String, here_tile: Vector2i) -> Array:
	var out: Array = []
	var c: Dictionary = GameQuery.player(session)
	var ptex: Texture2D = PortraitPicker.texture_for(c.get("portrait", {}))
	_set_hud_portrait(c.get("portrait", {}), int(c.get("realm_index", 0)))
	if here_tile.x >= 0:
		out.append(
			{
				"kind": "player",
				"place_id": here_id,
				"tile": here_tile,
				"player_tex": ptex,
				"tooltip":
				(
					"%s — %s — %s (%s)"
					% [
						c.name,
						c.realm_label,
						str(GameQuery.here(session).get("name", "")),
						_t("ui.map.click_character_sheet")
					]
				)
			}
		)
	var home: Dictionary = GameQuery.place(session, str(c.home_id)) if str(c.home_id) != "" else {}
	if not home.is_empty() and home.has("tile"):
		out.append(
			{
				"kind": "abode",
				"place_id": str(c.home_id),
				"tile": Vector2i(int(home.tile[0]), int(home.tile[1])),
				"tooltip": _t("ui.map.your_abode_at") + " " + str(home.name) + " (" + _t("ui.map.click_open_it") + ")"
			}
		)
	var known: Dictionary = {}
	var by_id: Dictionary = {}
	for pl in places:
		known[pl.id] = true
		by_id[pl.id] = pl
	var cfg: Dictionary = _bubble_cfg()
	var reach: float = float(cfg.get("trip_seasons", 1.0))
	var dist: Dictionary = BubbleModel.distances(
		here_id, {here_id: _trip_links(here_id, here_tile, places, reach)}, known, reach
	)
	var met_here: int = GameQuery.people_at(session, here_id).size()
	var kinds_by_place: Dictionary = {}
	for id in dist:
		var rec: Dictionary = by_id.get(id, {}).get("rec", {})
		var k: Dictionary = BubbleModel.kinds_for(
			rec,
			id == here_id,
			met_here,
			Advisor.can_work_here(session) if id == here_id else bool(rec.get("bounties", false)),
			Array(cfg.get("explore_kinds", []))
		)
		if not k.is_empty():
			kinds_by_place[id] = k
	var locked: bool = session.has_pending_event() or session.has_pending_mercy()
	for b in BubbleModel.build(kinds_by_place, dist, here_id, int(cfg.get("max", 12))):
		var pl: Dictionary = by_id.get(b.place_id, {})
		if pl.is_empty():
			continue
		var away: String = (
			_t("ui.map.here")
			if b.place_id == here_id
			else _t("ui.map.season_s_away", {"p0": "%.1f" % float(b.seasons)})
		)
		var lock: bool = locked and b.place_id == here_id and BubbleModel.is_free_here(b.kind) and b.kind == "market"
		var tip: String = (
			"%s — %s, %s%s"
			% [
				_kind_name(b.kind, int(b.count)),
				str(pl.name),
				away,
				(" — " + _t("ui.map.locked_while_an_event_waits_look_only")) if lock else ""
			]
		)
		out.append(
			{"kind": b.kind, "place_id": b.place_id, "count": b.count, "tile": pl.tile, "tooltip": tip, "locked": lock}
		)
	return out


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
	var met_here: int = GameQuery.people_at(session, here_id).size()
	var rows: Array = []
	var here_actions: Array = []
	var gp_by_pid: Dictionary = {}
	for raw_gp in GameQuery.map_great_projects(session):
		if raw_gp is Dictionary and str((raw_gp as Dictionary).get("place_id", "")) != "":
			gp_by_pid[str((raw_gp as Dictionary)["place_id"])] = (raw_gp as Dictionary).duplicate(true)
	for p in GameQuery.known_places(session):
		var is_here: bool = str(p.id) == here_id
		var kinds: Dictionary = BubbleModel.kinds_for(
			p,
			is_here,
			met_here,
			Advisor.can_work_here(session) if is_here else bool(p.get("bounties", false)),
			Array(cfg.get("explore_kinds", []))
		)
		var acts: Array = BubbleModel.KINDS.filter(func(k): return kinds.has(k))
		if is_here:
			here_actions = acts.filter(func(k): return BubbleModel.is_free_here(k))
			if not here_actions.has("refining"):
				here_actions.append("refining")
		var fee: Dictionary = session.teleport_fee(str(p.id))
		var blink_st: Dictionary = GameQuery.blink_status(session, str(p.id))
		var p_stats: Dictionary = p.get("stats", {}) as Dictionary if p.get("stats") is Dictionary else {}
		var row_d := {
			"id": str(p.id),
			"continent_id": int(p.get("continent_id", -1)),
			"name": str(p.name),
			"region": str(p.region_name),
			"kind": str(p.get("kind", "")),
			"danger": int(p.get("danger", 0)),
			"development": int(p.get("development", p_stats.get("development", 0))),
			"match": float(p.land_match),
			"holder": str(p.holder_name),
			"people": met_here if is_here else -1,
			"actions": acts,
			"here": is_here,
			"seasons": 0.0 if is_here else -1.0,
			"seasons_known": is_here,
			"fee": int(fee.get("fee", -1)) if not fee.is_empty() else -1,
			"can_blink": bool(blink_st.get("can_blink", false)),
		}
		var bm_v: Variant = p.get("black_market", null)
		if bm_v is Dictionary and not (bm_v as Dictionary).is_empty():
			var bm_d: Dictionary = (bm_v as Dictionary).duplicate(true)
			row_d["black_market"] = bm_d
			row_d["black_market_name"] = str(p.get("black_market_name", bm_d.get("name", "")))
			row_d["black_market_lore"] = str(p.get("black_market_lore", bm_d.get("lore", "")))
			row_d["black_market_opening"] = str(p.get("black_market_opening", bm_d.get("opening_condition", "")))
		var feats_v: Variant = p.get("features", null)
		if feats_v is Array and not (feats_v as Array).is_empty():
			row_d["features"] = (feats_v as Array).duplicate(true)
		var dr_v: Variant = p.get("direct_route", null)
		if dr_v is Dictionary and not (dr_v as Dictionary).is_empty():
			row_d["direct_route"] = (dr_v as Dictionary).duplicate(true)
		var nr_v: Variant = p.get("named_routes", null)
		if nr_v is Array and not (nr_v as Array).is_empty():
			row_d["named_routes"] = (nr_v as Array).duplicate(true)
		var all_nr_v: Variant = p.get("all_named_routes", null)
		if all_nr_v is Array and not (all_nr_v as Array).is_empty():
			row_d["all_named_routes"] = (all_nr_v as Array).duplicate(true)
		if gp_by_pid.has(str(p.id)):
			row_d["great_project"] = gp_by_pid[str(p.id)]
		rows.append(row_d)
	_sync_compact_windows(false)
	_places.open_panel(
		str(here.get("name", "")),
		here_actions,
		session.has_pending_event() or session.has_pending_mercy(),
		rows,
		session.clue_lines() if GameQuery.has_clues(session) else [],
		opener
	)
	_places.set_travel_posture(_travel_safe_roads)
	_sync_places_discovery_clues()
	if _places.selected_place_id() != "":
		_refresh_places_route_comparison(_places.selected_place_id())
	_refresh()


func _sync_places_discovery_clues() -> void:
	if _places == null or session == null:
		return
	var view_d: Dictionary = GameQuery.discovery_clues_view(session)
	var held_sets: Array = GameQuery.player_held_sets_for_rumor(session)
	_places.set_discovery_clues_view(view_d, held_sets)
	_places.set_held_sets_for_rumor(held_sets)


func _clear_travel_route_preview() -> void:
	if _last_travel_preview_key == "":
		return
	_last_travel_preview_key = ""
	if _map != null:
		_map.clear_travel_route_preview()


static func _subsample_trip_waypoints(raw_tiles: Array, max_pts: int = 36) -> Array:
	if raw_tiles.size() <= 2:
		return raw_tiles.duplicate()
	var n: int = raw_tiles.size()
	var stride: int = maxi(1, int(ceil(float(n) / float(maxi(4, max_pts)))))
	var out: Array = []
	for i in range(0, n, stride):
		out.append(raw_tiles[i])
	if out.is_empty() or out[out.size() - 1] != raw_tiles[n - 1]:
		out.append(raw_tiles[n - 1])
	return out


static func _extract_trip_hazard_waypoints(steps: Array, max_hazards: int = 10) -> Array:
	var out: Array = []
	var last_tile := Vector2i(-999, -999)
	for raw_st in steps:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var d_val: int = int(st.get("danger", 1))
		var h_val: float = float(st.get("hazard", 0.0))
		if d_val < 3 and h_val < 0.65:
			continue
		var tv: Variant = st.get("tile", null)
		if not (tv is Vector2i):
			continue
		var vi: Vector2i = tv as Vector2i
		if last_tile.x >= 0 and Vector2(vi - last_tile).length() < 4.0:
			continue
		last_tile = vi
		out.append({"tile": vi, "danger": d_val, "hazard": h_val})
		if out.size() >= max_hazards:
			break
	return out


func _sync_travel_route_preview(dest_id: String, safe_roads: bool) -> void:
	if _map == null or session == null or gd == null or dest_id == "":
		_clear_travel_route_preview()
		return
	var here: Dictionary = GameQuery.here(session)
	var dest: Dictionary = GameQuery.place(session, dest_id)
	if not here.has("tile") or not dest.has("tile") or str(here.get("id", "")) == dest_id:
		_clear_travel_route_preview()
		return
	var src_t := Vector2i(int(here.tile[0]), int(here.tile[1]))
	var dst_t := Vector2i(int(dest.tile[0]), int(dest.tile[1]))
	var cache_k: String = "%d,%d->%d,%d|%s" % [src_t.x, src_t.y, dst_t.x, dst_t.y, str(safe_roads)]
	if cache_k == _last_travel_preview_key:
		return
	_last_travel_preview_key = cache_k
	var tg: TravelGrid = TravelGrid.of(gd)
	if tg == null or not tg.errors.is_empty():
		_map.clear_travel_route_preview()
		return
	var spd: float = maxf(0.1, GameQuery.travel_factor(session))
	var fast_trip: Dictionary = tg.trip(src_t, dst_t, "ground", spd)
	var safe_trip: Dictionary = tg.trip_safe_roads(src_t, dst_t, spd)
	var fast_pts: Array = _subsample_trip_waypoints(Array(fast_trip.get("tiles", [])))
	var safe_pts: Array = _subsample_trip_waypoints(Array(safe_trip.get("tiles", [])))
	var active_steps: Array = (
		Array(safe_trip.get("steps", []))
		if (safe_roads and not safe_pts.is_empty())
		else Array(fast_trip.get("steps", []))
	)
	var hz_pts: Array = _extract_trip_hazard_waypoints(active_steps)
	_map.set_travel_route_preview(dest_id, fast_pts, safe_pts, hz_pts, safe_roads)


func _refresh_places_route_comparison(place_id: String) -> void:
	if _places == null or session == null or place_id == "":
		return
	var cmp: Dictionary = GameQuery.places_travel_comparison(session, place_id)
	if not bool(cmp.get("ok", false)):
		return
	_places.set_route_comparison(
		place_id, Dictionary(cmp.get("fastest", {})), Dictionary(cmp.get("safest", {}))
	)
	_sync_travel_route_preview(place_id, _travel_safe_roads)


func _on_travel_posture_changed(safe_roads: bool) -> void:
	_travel_safe_roads = safe_roads
	if turn != null:
		turn.travel_safe_roads = safe_roads
	if _places != null and _places.selected_place_id() != "":
		_refresh_places_route_comparison(_places.selected_place_id())
	elif turn != null and turn.destination_id != "":
		_sync_travel_route_preview(turn.destination_id, safe_roads)


func _on_clue_corroborate_requested(clue_id: String, contact_npc_id: String) -> void:
	if _busy() or session == null or clue_id == "" or contact_npc_id == "":
		return
	_job_kind = "clue_action"
	_job.start(session.run.bind(session.corroborate_discovery_clue.bind(clue_id, contact_npc_id)))


func _on_clue_discard_requested(clue_id: String) -> void:
	if _busy() or session == null or clue_id == "":
		return
	_job_kind = "clue_action"
	_job.start(session.run.bind(session.discard_discovery_clue.bind(clue_id)))


func _on_clue_action_done(res: Dictionary) -> void:
	var msg: String = _localize_action_line(res)
	if msg != "" and _toast_stack != null:
		_toast_stack.push_toast({"text": msg, "kind": "action" if bool(res.get("ok", false)) else "warning"})
	_sync_places_discovery_clues()
	_refresh()


func _fill_place_routes() -> void:
	if not _places.visible or _busy():
		return
	for id in _places.pending_ids().slice(0, int(_greybox().get("routes_per_frame", 3))):
		_places.set_seasons(id, GameQuery.route_seasons(session, id))


func _rebuild_places() -> void:
	if _places.visible:
		_places.close_panel()
		_toggle_places(_places_button)


func _on_places_selected(place_id: String) -> void:
	var rec: Dictionary = GameQuery.place(session, place_id)
	if rec.has("tile"):
		_map.centre_on(Vector2i(int(rec.tile[0]), int(rec.tile[1])))
	_refresh_places_route_comparison(place_id)


func _on_panel_travel_requested(place_id: String) -> void:
	if _busy() or place_id == "":
		return
	_panel.close_panel()
	_open_comparison(TurnController.FOCUS_TRAVEL, place_id)


func _on_panel_action_requested(action: String, args: Array) -> void:
	if _busy():
		return
	match action:
		"cultivate":
			_panel.close_panel()
			_open_comparison(TurnController.FOCUS_CULTIVATE, "")
		"people":
			var pid: String = str(args[0]) if not args.is_empty() else _here_id()
			if pid != "":
				_sync_compact_windows(false)
				_open_people_here(pid)
		"market":
			var pid: String = str(args[0]) if not args.is_empty() else _here_id()
			if pid != "":
				_sync_compact_windows(false)
				_open_market(pid)
		"province":
			if not args.is_empty():
				_open_province(int(args[0]))
		"sect":
			var sid: String = str(args[0]) if not args.is_empty() else ""
			if sid != "":
				_open_window("sect", sid, "", _panel)
		"teleport":
			var tp_id: String = str(args[0]) if not args.is_empty() else ""
			if tp_id != "":
				_panel.close_panel()
				_on_window_action("map", "teleport", [tp_id])
		"blink":
			var bl_id: String = str(args[0]) if not args.is_empty() else ""
			if bl_id != "":
				_panel.close_panel()
				_on_window_action("map", "blink", [bl_id])
		"search":
			_panel.close_panel()
			_on_window_action("map", "search", [])
		"open_abode":
			if args.size() >= 2:
				_panel.close_panel()
				_on_window_action("map", "open_abode", [int(args[0]), int(args[1])])


func _on_panel_link_activated(kind: String, target_id: String) -> void:
	if _busy() or target_id == "":
		return
	match kind:
		"province":
			_open_province(int(target_id))
		"sect":
			_open_window("sect", target_id, "", _panel)
		"place":
			_open_place_details(target_id)
		"region":
			for rg in GameQuery.regions(session):
				if rg is Dictionary:
					var rgd: Dictionary = rg as Dictionary
					if str(rgd.get("id", "")) == target_id or str(rgd.get("name", "")) == target_id:
						var ctr: Array = Array(rgd.get("centre", []))
						if ctr.size() >= 2:
							_map.centre_on(Vector2i(int(ctr[0]), int(ctr[1])))
						break


func _close_context_menu() -> void:
	if _context_menu != null and _context_menu.is_open():
		_context_menu.close_menu()


func _on_map_context_requested(screen_pos: Vector2, info: Dictionary) -> void:
	if _busy() or session == null or not bool(info.get("in_bounds", false)):
		return
	if (
		(_menu != null and _menu.visible)
		or (_fight != null and _fight.visible)
		or (_full != null and _full.visible)
		or (_dim != null and _dim.visible)
	):
		return
	if _tips != null:
		_tips.close_all()

	var tile_v: Variant = info.get("tile", Vector2i(-1, -1))
	if not (tile_v is Vector2i):
		return
	var tile: Vector2i = tile_v as Vector2i
	var prov_id: int = int(info.get("province_id", 0))
	var grid: ContinentGrid = _continent_grid if _continent_grid != null else _map.continent_grid()
	var tile_d: Dictionary = GameQuery.tile_land_details(session, tile.x, tile.y, grid, prov_id)
	if tile_d.is_empty():
		return

	var place_id: String = str(info.get("place_id", ""))
	var place_name: String = str(info.get("place_name", ""))
	var prov: Dictionary = GameQuery.province(session, prov_id) if prov_id > 0 else {}
	var prov_name: String = str(prov.get("name", ""))
	var region_id: String = str(tile_d.get("region_id", ""))
	var region_name: String = str(tile_d.get("region_name", ""))
	var holder_id: String = str(tile_d.get("holder_id", ""))
	var holder_name: String = str(tile_d.get("holder_name", ""))
	var biome_key: String = str(tile_d.get("biome", ""))
	var biome_lbl: String = _PlaceLandPlate.biome_label(_loc(), biome_key)
	var density: float = float(tile_d.get("density", 0.0))

	var items: Array = []
	var here_id_ctx: String = _here_id()
	var blocked_ctx: bool = _has_blocking_event() or _is_ended_playthrough()
	if place_id != "" and place_name != "":
		if place_id != here_id_ctx:
			var r_seas: float = GameQuery.route_seasons(session, place_id)
			var tr_tag: String = (
				_t("ui.map.context.tag_travel_seasons", {"p0": "%.1f" % r_seas})
				if r_seas >= 0.0
				else _t("ui.map.travel_here")
			)
			items.append(
				{
					"id": "travel",
					"label": _t("ui.map.context.travel_to", {"p0": place_name}),
					"tag": tr_tag,
					"disabled": blocked_ctx,
					"payload": {"place_id": place_id, "place_name": place_name},
				}
			)
			var tp_fee_d: Dictionary = session.teleport_fee(place_id)
			if not tp_fee_d.is_empty() and int(tp_fee_d.get("fee", -1)) >= 0:
				var fee_n: int = int(tp_fee_d.get("fee", 0))
				var p_stones: int = int(GameQuery.player(session).get("linh_thach", 0))
				items.append(
					{
						"id": "teleport",
						"label": _t("ui.map.context.teleport_to", {"p0": place_name}),
						"tag": _t("ui.text_panel.teleport_fee_pill", {"p0": HudReadouts.stones_text(float(fee_n))}),
						"disabled": blocked_ctx or p_stones < fee_n,
						"payload": {"place_id": place_id},
					}
				)
			var bl_ctx: Dictionary = GameQuery.blink_status(session, place_id)
			if bool(bl_ctx.get("can_blink", false)):
				items.append(
					{
						"id": "blink",
						"label": _t("ui.map.context.blink_to", {"p0": place_name}),
						"tag": _t("ui.text_panel.blink_ready_pill"),
						"disabled": blocked_ctx,
						"payload": {"place_id": place_id},
					}
				)
		items.append(
			{
				"id": "place",
				"label": place_name,
				"tag": _t("ui.map.context.tag_place"),
				"payload": {"place_id": place_id},
			}
		)
	if holder_id != "" and holder_name != "":
		items.append(
			{
				"id": "country",
				"label": holder_name,
				"tag": _t("ui.map.context.tag_country"),
				"payload": {"sect_id": holder_id, "region_id": region_id},
			}
		)
	elif region_name != "":
		items.append(
			{
				"id": "region",
				"label": region_name,
				"tag": _t("ui.map.context.tag_region_unheld"),
				"payload": {"region_id": region_id, "region_name": region_name},
			}
		)
	if prov_id > 0 and prov_name != "":
		items.append(
			{
				"id": "province",
				"label": prov_name,
				"tag": _t("ui.map.context.tag_province"),
				"payload": {"province_id": prov_id},
			}
		)
	var tile_tag: String = (
		_t("ui.map.context.tag_tile_qi", {"p0": "%.2f" % density})
		if density > 0.0
		else _t("ui.map.context.tag_tile")
	)
	items.append(
		{
			"id": "tile",
			"label": "%s (%d, %d)" % [biome_lbl, tile.x, tile.y],
			"tag": tile_tag,
			"payload": {"tile": [tile.x, tile.y], "province_id": prov_id},
		}
	)
	if place_id == "":
		var oa_prev: Dictionary = GameQuery.open_abode_preview(session, tile.x, tile.y)
		if bool(oa_prev.get("ok", false)):
			var oa_cost: int = int(oa_prev.get("cost", 0))
			items.append(
				{
					"id": "open_abode",
					"label": _t("ui.map.context.open_abode_here"),
					"tag": "%s LT" % HudReadouts.stones_text(float(oa_cost)),
					"disabled": blocked_ctx or not bool(oa_prev.get("affordable", false)),
					"payload": {"tile": [tile.x, tile.y]},
				}
			)

	var header_title: String = (
		place_name if (place_id != "" and place_name != "") else (prov_name if prov_name != "" else biome_lbl)
	)
	var header_sub: String = (
		"%s · (%d, %d)" % [region_name, tile.x, tile.y]
		if region_name != ""
		else "(%d, %d)" % [tile.x, tile.y]
	)
	var vp_sz: Vector2 = get_viewport_rect().size if is_inside_tree() else size
	_context_menu.open_at(screen_pos, header_title, header_sub, items, vp_sz)


func _on_map_context_right_clicked_outside(screen_pos: Vector2) -> void:
	if _busy() or session == null or _map == null:
		return
	for blocker in _zones + [_panel, _win, _places]:
		if blocker is Control and (blocker as Control).visible:
			if (blocker as Control).get_global_rect().has_point(screen_pos):
				return
	var local_p: Vector2 = screen_pos - _map.global_position
	if not Rect2(Vector2.ZERO, _map.size).has_point(local_p):
		return
	var info: Dictionary = _map.context_info_at(local_p)
	if bool(info.get("in_bounds", false)):
		_on_map_context_requested(screen_pos, info)


func _on_map_context_option(action: String, payload: Dictionary) -> void:
	if _busy() or session == null:
		return
	match action:
		"travel":
			var tr_pid: String = str(payload.get("place_id", ""))
			var tr_nm: String = str(payload.get("place_name", tr_pid))
			if tr_pid != "" and turn != null:
				turn.choose_travel(tr_pid, tr_nm)
				_refresh()
				_toast_stack.push_toast(
					{
						"text": _t("ui.turn.travel_to", {"place": tr_nm}),
						"kind": "action",
						"icon": "sym_travel",
					}
				)
		"teleport":
			var tp_pid: String = str(payload.get("place_id", ""))
			if tp_pid != "":
				_on_window_action("map", "teleport", [tp_pid])
		"blink":
			var bl_pid: String = str(payload.get("place_id", ""))
			if bl_pid != "":
				_on_window_action("map", "blink", [bl_pid])
		"open_abode":
			var oa_arr: Array = Array(payload.get("tile", []))
			if oa_arr.size() >= 2:
				_on_window_action("map", "open_abode", [int(oa_arr[0]), int(oa_arr[1])])
		"place":
			var pid: String = str(payload.get("place_id", ""))
			if pid != "":
				_open_place_details(pid, _map)
		"country":
			var sid: String = str(payload.get("sect_id", ""))
			if sid != "":
				_open_window("sect", sid, "", _map)
		"region":
			var rid: String = str(payload.get("region_id", payload.get("region_name", "")))
			if rid != "":
				_on_panel_link_activated("region", rid)
		"province":
			var prov_id: int = int(payload.get("province_id", 0))
			if prov_id > 0:
				_open_province(prov_id)
		"tile":
			var t_arr: Array = Array(payload.get("tile", []))
			if t_arr.size() >= 2:
				_open_tile_details(Vector2i(int(t_arr[0]), int(t_arr[1])), _map)


func _format_tile_road(road_v: int) -> String:
	match road_v:
		ContinentGrid.ROAD_ROAD:
			return _t("ui.tile.road.road")
		ContinentGrid.ROAD_TRUNK:
			return _t("ui.tile.road.trunk")
		ContinentGrid.ROAD_LANE:
			return _t("ui.tile.road.lane")
		_:
			return ""


func _format_tile_feature(key: String) -> String:
	var k: String = key.strip_edges().to_lower()
	if k == "":
		return ""
	var lkey: String = "ui.tile.feature." + k
	var tr_s: String = _t(lkey)
	if tr_s != lkey:
		return tr_s
	return k.replace("_", " ").capitalize()


## Opens the rich Tile Details inspector in Z6 [TextPanel] for grid coordinate [param tile], selecting a context-matched
## 16:9 landscape painting via [method PortraitPicker.tile_painting_for] and rendering the 3-tier Geomantic Plate.
func _open_tile_details(tile: Vector2i, opener: Control = null) -> void:
	if _busy() or session == null:
		return
	var grid: ContinentGrid = _continent_grid if _continent_grid != null else _map.continent_grid()
	var prov_id: int = _map.province_at(_map.tile_to_local(tile))
	var tile_d: Dictionary = GameQuery.tile_land_details(session, tile.x, tile.y, grid, prov_id)
	if tile_d.is_empty():
		return
	_close_context_menu()
	if _tips != null:
		_tips.close_all()
	_places.close_panel()
	_win.close_panel()

	var biome_key: String = str(tile_d.get("biome", ""))
	var biome_lbl: String = _PlaceLandPlate.biome_label(_loc(), biome_key)
	var art_ctx: Dictionary = Dictionary(tile_d.get("art_context", {}))
	var art: Texture2D = (
		PortraitPicker.tile_painting_for(art_ctx)
		if not art_ctx.is_empty()
		else PortraitPicker.tile_painting(biome_key, tile.x, tile.y)
	)
	if art == null:
		art = PortraitPicker.tile_painting(biome_key, tile.x, tile.y)
	var is_water: bool = bool(tile_d.get("is_water", false))

	var prov: Dictionary = GameQuery.province(session, prov_id) if prov_id > 0 else {}
	var prov_name: String = str(prov.get("name", ""))
	var region_id: String = str(tile_d.get("region_id", ""))
	var region_name: String = str(tile_d.get("region_name", ""))
	var holder_id: String = str(tile_d.get("holder_id", ""))
	var holder_name: String = str(tile_d.get("holder_name", ""))

	# Build localized terrain composition summary (biome blend + elevation, plus road/waterway & terrain features).
	var mix_parts: PackedStringArray = []
	for raw_bm in Array(tile_d.get("biome_mix", [])):
		if raw_bm is Dictionary:
			var bm: Dictionary = raw_bm as Dictionary
			var b_lbl: String = _PlaceLandPlate.biome_label(_loc(), str(bm.get("key", "")))
			var b_sh: int = int(bm.get("share", 0))
			if b_lbl != "" and b_sh > 0:
				mix_parts.append("%d%% %s" % [b_sh, b_lbl])
	var elev_m: int = int(tile_d.get("elevation_m", 0))
	var look_bits: PackedStringArray = []
	if not mix_parts.is_empty():
		look_bits.append(" · ".join(mix_parts))
	look_bits.append(_t("ui.tile.elevation_m", {"p0": elev_m}))
	var look_text: String = "\n".join(look_bits)

	var lore_bits: PackedStringArray = []
	var road_lbl: String = _format_tile_road(int(tile_d.get("road", ContinentGrid.ROAD_NONE)))
	if road_lbl != "":
		lore_bits.append(_t("ui.tile.route_status", {"p0": road_lbl}))
	var feat_names: PackedStringArray = []
	for fk in PackedStringArray(tile_d.get("features", PackedStringArray())):
		var fn: String = _format_tile_feature(str(fk))
		if fn != "":
			feat_names.append(fn)
	if not feat_names.is_empty():
		lore_bits.append(_t("ui.tile.features_line", {"p0": ", ".join(feat_names)}))
	var lore_text: String = "\n".join(lore_bits)

	var links: Array = []
	if prov_id > 0 and prov_name != "":
		links.append({"label": _t_dyn("View Province") + ": " + prov_name, "kind": "province", "id": str(prov_id)})
	if holder_id != "" and holder_name != "":
		links.append({"label": holder_name, "kind": "sect", "id": holder_id})
	for kp in Array(tile_d.get("known_places_here", [])):
		if kp is Dictionary:
			var kpd: Dictionary = kp as Dictionary
			var kpid: String = str(kpd.get("id", ""))
			var kpnm: String = str(kpd.get("name", ""))
			if kpid != "" and kpnm != "":
				links.append({"label": kpnm, "kind": "place", "id": kpid})

	var tile_secondary: Array = []
	if not is_water:
		var oa_tile: Dictionary = GameQuery.open_abode_preview(session, tile.x, tile.y)
		if bool(oa_tile.get("ok", false)):
			tile_secondary.append(
				{
					"label": _t(
						"ui.map.open_abode_tile_btn",
						{"p0": HudReadouts.stones_text(float(oa_tile.get("cost", 0)))}
					),
					"action": "open_abode",
					"args": [tile.x, tile.y],
				}
			)
	var payload: Dictionary = {
		"name": "%s (%d, %d)" % [biome_lbl, tile.x, tile.y],
		"kind": "water_tile" if is_water else "wilderness_tile",
		"province_id": prov_id,
		"province_name": prov_name,
		"region": region_name,
		"region_id": region_id,
		"holder": holder_name,
		"holder_id": holder_id,
		"look": look_text,
		"lore": lore_text,
		"biome": biome_key,
		"tile": [tile.x, tile.y],
		"density": float(tile_d.get("density", 0.0)),
		"land_match": float(tile_d.get("land_match", 0.0)),
		"danger": int(tile_d.get("danger", 0)),
		"temp_c": float(tile_d.get("temp_c", 0.0)),
		"rain_mm": int(tile_d.get("rain_mm", 0)),
		"shares_map": Dictionary(tile_d.get("shares_map", {})).duplicate(true),
		"variants_map": Dictionary(tile_d.get("variants_map", {})).duplicate(true),
		"density_breakdown": Dictionary(tile_d.get("density_breakdown", {})).duplicate(true),
		"land_match_lines": Array(tile_d.get("land_match_lines", [])).duplicate(true),
		"player_elements": PackedStringArray(tile_d.get("player_elements", PackedStringArray())),
		"colourblind": _map.is_colourblind(),
		"links": links,
		"secondary_actions": tile_secondary,
	}

	_sync_compact_windows(false)
	if _panel != null and _panel.has_method("set_colourblind"):
		_panel.call("set_colourblind", _map.is_colourblind())
	var eff_opener: Control = opener if opener != null else _map
	_panel.open_place_details(payload, eff_opener, art)


func _open_place_details(place_id: String, opener: Control = null) -> void:
	if _busy() or place_id == "":
		return
	var rec: Dictionary = GameQuery.place(session, place_id)
	if rec.is_empty():
		return
	_close_context_menu()
	if _tips != null:
		_tips.close_all()
	_places.close_panel()
	_win.close_panel()

	var cid: int = int(rec.get("continent_id", -1))
	var art: Texture2D = PortraitPicker.place_painting(cid)
	if art == null and cid >= 0:
		art = _map.place_art(cid)

	var lore: Dictionary = GameQuery.place_lore(session, place_id)
	var is_here: bool = place_id == _here_id()
	var qi: Dictionary = Dictionary(rec.get("qi", {}))
	var tile_arr: Array = Array(rec.get("tile", []))

	# Resolve parent province from tile via MapView, falling back to GameQuery.provinces scan.
	var prov_id: int = 0
	var prov: Dictionary = {}
	if tile_arr.size() >= 2:
		prov_id = _map.province_at(_map.tile_to_local(Vector2i(int(tile_arr[0]), int(tile_arr[1]))))
	if prov_id > 0:
		prov = GameQuery.province(session, prov_id)
	if prov.is_empty() and cid >= 0:
		for raw_pr in GameQuery.provinces(session):
			if not (raw_pr is Dictionary):
				continue
			var pr: Dictionary = raw_pr as Dictionary
			for raw_pp in Array(pr.get("places", [])):
				if raw_pp is Dictionary and int((raw_pp as Dictionary).get("id", -1)) == cid:
					prov_id = int(pr.get("id", 0))
					prov = GameQuery.province(session, prov_id)
					break
			if not prov.is_empty():
				break
	var prov_name: String = str(prov.get("name", ""))
	var name_han: String = str(rec.get("name_han", ""))
	var gloss: String = str(rec.get("gloss", ""))
	if (name_han == "" or gloss == "") and not prov.is_empty() and cid >= 0:
		for raw_pp in Array(prov.get("places", [])):
			if raw_pp is Dictionary and int((raw_pp as Dictionary).get("id", -1)) == cid:
				var pp: Dictionary = raw_pp as Dictionary
				if name_han == "":
					name_han = str(pp.get("name_han", ""))
				if gloss == "":
					gloss = str(pp.get("gloss", ""))
				break

	var land_d: Dictionary = GameQuery.place_land_details(session, place_id)
	var shares_map: Dictionary = Dictionary(land_d.get("shares_map", qi.get("shares", {})))
	var variants_map: Dictionary = Dictionary(land_d.get("variants_map", {}))
	var density_bd: Dictionary = Dictionary(land_d.get("density_breakdown", {}))
	var land_match_lines: Array = Array(land_d.get("land_match_lines", []))
	var player_elements: PackedStringArray = PackedStringArray(land_d.get("player_elements", PackedStringArray()))
	var layer3_items: Array = Array(land_d.get("layer3_items", []))
	var site_data: Dictionary = Dictionary(land_d.get("site_data", rec.get("site", {})))
	var great_project: Dictionary = Dictionary(land_d.get("great_project", {}))

	var payload: Dictionary = {
		"id": place_id,
		"continent_id": cid,
		"name": str(rec.get("name", "")),
		"name_han": name_han,
		"gloss": gloss,
		"kind": str(rec.get("kind", "")),
		"region": str(rec.get("region_name", "")),
		"region_id": str(rec.get("region_id", "")),
		"holder": str(rec.get("holder_name", "")),
		"holder_id": str(rec.get("holder", "")),
		"province_id": prov_id,
		"province_name": prov_name,
		"look": str(lore.get("look", "")),
		"lore": str(lore.get("lore", "")),
		"history": str(lore.get("history", "")),
		"here": is_here,
		"biome": str(qi.get("part_biome", rec.get("biome", ""))),
		"tile": tile_arr,
		"shares_map": shares_map,
		"variants_map": variants_map,
		"density_breakdown": density_bd,
		"land_match_lines": land_match_lines,
		"player_elements": player_elements,
		"layer3_items": layer3_items,
		"site_data": site_data,
		"great_project": great_project,
		"colourblind": _map.is_colourblind(),
	}
	if rec.has("density") or qi.has("land_density"):
		payload["density"] = float(rec.get("density", float(qi.get("land_density", 1.0))))
	if not qi.is_empty():
		var lm_v: float = float(land_d.get("land_match", 0.0))
		payload["land_match"] = lm_v if lm_v > 0.0 else float(rec.get("land_match", 0.0))
	if rec.has("danger"):
		payload["danger"] = int(rec.get("danger", 0))
	if rec.has("temp_c"):
		payload["temp_c"] = float(rec.get("temp_c", 0.0))
		payload["rain_mm"] = int(rec.get("rain_mm", 0))
	if not is_here:
		var r_seasons: float = GameQuery.route_seasons(session, place_id)
		if r_seasons >= 0.0:
			payload["route_seasons"] = r_seasons
		var fee_d: Dictionary = session.teleport_fee(place_id)
		if not fee_d.is_empty() and int(fee_d.get("fee", -1)) >= 0:
			payload["teleport_fee"] = int(fee_d.get("fee", -1))
		var bl_p: Dictionary = GameQuery.blink_status(session, place_id)
		if bool(bl_p.get("can_blink", false)):
			payload["blink_ready"] = true

	var ended: bool = _is_ended_playthrough()
	var blocked: bool = _has_blocking_event()
	if ended:
		payload["locked"] = true
		payload["lock_reason"] = _t("ui.map.this_life_has_ended_actions_are_disabled_in")
	elif blocked:
		payload["locked"] = true
		payload["lock_reason"] = _t("ui.text_panel.locked_while_an_event_waits_look_only")

	var links: Array = []
	if prov_id > 0 and prov_name != "":
		links.append({"label": _t_dyn("View Province") + ": " + prov_name, "kind": "province", "id": str(prov_id)})
	var holder_id_s: String = str(rec.get("holder", ""))
	var holder_name_s: String = str(rec.get("holder_name", ""))
	if holder_id_s != "" and holder_name_s != "":
		links.append({"label": holder_name_s, "kind": "sect", "id": holder_id_s})
	var nearby_added: int = 0
	var prov_place_ids: Dictionary = Dictionary(prov.get("place_ids", {}))
	for raw_pp in Array(prov.get("places", [])):
		if nearby_added >= 3:
			break
		if not (raw_pp is Dictionary):
			continue
		var pp: Dictionary = raw_pp as Dictionary
		var other_sid: String = str(prov_place_ids.get(str(int(pp.get("id", -1))), ""))
		if other_sid != "" and other_sid != place_id:
			var other_nm: String = str(pp.get("name", ""))
			if other_nm != "":
				links.append({"label": other_nm, "kind": "place", "id": other_sid})
				nearby_added += 1
	payload["links"] = links

	if is_here:
		payload["primary_action"] = "cultivate"
		payload["primary_label"] = _t_dyn("Cultivate here")
		var secondary: Array = []
		var people_cnt: int = GameQuery.people_at(session, place_id).size()
		if people_cnt > 0:
			secondary.append({
				"label": _t("ui.map.people_here") + " (%d)" % people_cnt,
				"action": "people",
				"args": [place_id],
			})
		var kinds: Dictionary = BubbleModel.kinds_for(
			rec,
			true,
			people_cnt,
			Advisor.can_work_here(session),
			Array(_bubble_cfg().get("explore_kinds", []))
		)
		if kinds.has("market"):
			secondary.append({
				"label": _t("ui.map.market"),
				"action": "market",
				"args": [place_id],
			})
		if GameQuery.has_clues_in_current_region(session):
			secondary.append({
				"label": _t("ui.places.search_wilds_btn"),
				"action": "search",
				"args": [],
			})
		payload["secondary_actions"] = secondary
	else:
		payload["primary_action"] = "travel"
		payload["primary_label"] = _t("ui.map.travel_here")
		var remote_sec: Array = []
		if int(payload.get("teleport_fee", -1)) >= 0:
			remote_sec.append({
				"label": _t("ui.places.teleport_fee_btn", {"p0": HudReadouts.stones_text(float(payload["teleport_fee"]))}),
				"action": "teleport",
				"args": [place_id],
			})
		if bool(payload.get("blink_ready", false)):
			remote_sec.append({
				"label": _t("ui.places.blink_btn"),
				"action": "blink",
				"args": [place_id],
			})
		if not remote_sec.is_empty():
			payload["secondary_actions"] = remote_sec

	_sync_compact_windows(false)
	if _panel != null and _panel.has_method("set_colourblind"):
		_panel.call("set_colourblind", _map.is_colourblind())
	var eff_opener: Control = opener if opener != null else _places_button
	_panel.open_place_details(payload, eff_opener, art)


func _open_province(province_id: int) -> void:
	if _busy() or province_id <= 0:
		return
	_close_context_menu()
	if _tips != null:
		_tips.close_all()
	_places.close_panel()
	_panel.close_panel()
	_open_window("provinces", str(province_id), "", _map)


func _set_province_mode(mode: String) -> void:
	if session == null:
		return
	var colours: Dictionary = {}
	var goods_map: Dictionary = {}
	var lens_markers: Array = []
	var lens_meta: Dictionary = {}
	var provs: Array = GameQuery.provinces(session)
	var cb_on: bool = _map.is_colourblind()
	if mode == "development":
		var top: float = 1.0
		for r in provs:
			top = maxf(top, float(r.get("stats", {}).get("development", 0)))
		for r in provs:
			var c := Color(0.96, 0.9, 0.72).lerp(
				Color(0.62, 0.12, 0.08), sqrt(clampf(float(r.get("stats", {}).get("development", 0)) / top, 0.0, 1.0))
			)
			colours[int(r.id)] = Color(c, 0.85 if str(r.get("kind", "")) == "settlement" else 0.35)
	elif mode == "goods":
		var hue: Dictionary = MapView.goods_palette(cb_on)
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
					colours[pid_i] = Color(hue[k] as Color, 0.85 if str(r.get("kind", "")) == "settlement" else 0.45)
			var g_icon: String = str(st.get("main_good_icon", ""))
			var g_item: String = str(st.get("main_good_item", ""))
			var g_name: String = str(st.get("main_good_item_name", ""))
			if g_icon != "" or g_item != "" or g != "":
				var r_name: String = str(r.get("region_name", ""))
				goods_map[pid_i] = {
					"icon": g_icon,
					"good_id": g_item,
					"class_id": g,
					"name": g_name if g_name != "" else g,
					"kind": str(r.get("kind", "")),
					"is_specialty": bool(st.get("main_good_is_specialty", false)),
					"output_lt": float(st.get("main_good_output", 0.0)),
					"region_name": r_name if r_name != "" else str(reg_names.get(int(r.get("region", 0)), "")),
					"class_label": ProvinceWindow.good_name(g, _loc()) if g != "" else ""
				}
	var lens_trade_links: Array = []
	var lens_prov_borders: Dictionary = {}
	if mode == MapView.MODE_DIPLO_WAR:
		var war_data: Dictionary = _build_diplo_war_lens(provs, cb_on)
		colours = Dictionary(war_data.get("colours", {}))
		lens_markers = Array(war_data.get("markers", []))
		lens_meta = Dictionary(war_data.get("meta", {}))
		lens_prov_borders = Dictionary(war_data.get("borders", {}))
	elif mode == MapView.MODE_MARKET_AUCTIONS:
		var mkt_data: Dictionary = _build_market_auctions_lens(provs, cb_on)
		colours = Dictionary(mkt_data.get("colours", {}))
		lens_markers = Array(mkt_data.get("markers", []))
		lens_meta = Dictionary(mkt_data.get("meta", {}))
		lens_trade_links = Array(mkt_data.get("trade_links", []))
	elif mode == MapView.MODE_QI_DANGER:
		var qd_data: Dictionary = _build_qi_danger_lens(provs, cb_on)
		colours = Dictionary(qd_data.get("colours", {}))
		lens_markers = Array(qd_data.get("markers", []))
		lens_meta = Dictionary(qd_data.get("meta", {}))
		lens_prov_borders = Dictionary(qd_data.get("borders", {}))
	_active_map_mode = mode
	for k in _mode_buttons:
		var mb: Button = _mode_buttons[k] as Button
		mb.set_pressed_no_signal(k == mode)
		var bar_ctl: Node = mb.get_node_or_null("ActiveAccentBar")
		if bar_ctl is Control:
			(bar_ctl as Control).queue_redraw()
	if MapView.is_strategic_lens(mode):
		_map.set_strategic_lens(mode, colours, lens_markers, lens_meta, lens_trade_links, lens_prov_borders)
		_map.set_province_goods({})
	else:
		_map.set_province_colours(colours, mode)
		_map.set_province_goods(goods_map if mode == "goods" else {})
	_update_mode_legend(mode)
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()


func _build_diplo_war_lens(provs: Array, cb_on: bool) -> Dictionary:
	var colours: Dictionary = {}
	var markers: Array = []
	var meta: Dictionary = {}
	var borders: Dictionary = {}
	var lens_d: Dictionary = GameQuery.diplo_war_lens(session)
	var war_sects_raw: Dictionary = Dictionary(lens_d.get("war_sects", {}))
	var war_sects: Dictionary = {}  # sect_id -> Array[String] summary lines
	for sid_k in war_sects_raw.keys():
		var lines_w: Array = []
		for raw_we in Array(war_sects_raw[sid_k]):
			if raw_we is Dictionary:
				var we: Dictionary = raw_we as Dictionary
				var ws_i: int = int(we.get("ws", we.get("score", 0)))
				lines_w.append(
					_tf(
						"ui.map.lens.war_vs_score",
						"At war with {foe} (score {score})",
						{"foe": str(we.get("foe_name", we.get("foe_id", ""))), "score": ws_i}
					)
				)
		if not lines_w.is_empty():
			war_sects[str(sid_k)] = lines_w
	var player_sect_id: String = str(GameQuery.player(session).get("sect_id", ""))
	var ally_sects: Dictionary = {}
	var feud_sects: Dictionary = {}
	var truce_sects: Dictionary = {}
	var breach_sects: Dictionary = {}
	if player_sect_id != "":
		var sv_p: Dictionary = GameQuery.sect(session, player_sect_id)
		var diplo_p: Dictionary = Dictionary(sv_p.get("diplomacy", {}))
		for raw_al in Array(diplo_p.get("allies", [])):
			if raw_al is Dictionary:
				var aid_s: String = str((raw_al as Dictionary).get("id", (raw_al as Dictionary).get("sect_id", "")))
				if aid_s != "":
					ally_sects[aid_s] = str((raw_al as Dictionary).get("name", aid_s))
		for raw_rv in Array(diplo_p.get("rivals", [])):
			if raw_rv is Dictionary:
				var rid_s: String = str((raw_rv as Dictionary).get("id", (raw_rv as Dictionary).get("sect_id", "")))
				if rid_s != "":
					feud_sects[rid_s] = str((raw_rv as Dictionary).get("name", rid_s))
		for raw_tr in Array(diplo_p.get("truces", [])):
			if raw_tr is Dictionary:
				var tid_s: String = str((raw_tr as Dictionary).get("id", (raw_tr as Dictionary).get("sect_id", "")))
				if tid_s != "":
					truce_sects[tid_s] = int((raw_tr as Dictionary).get("seasons_left", (raw_tr as Dictionary).get("seasons", 0)))
		var pol_p: Dictionary = GameQuery.sect_politics_detail(session, player_sect_id)
		var pet_d: Dictionary = Dictionary(Dictionary(pol_p.get("levers", {})).get(SectPolitics.LEVER_PETITION_THIEN_XU, {}))
		for raw_pt in Array(pet_d.get("eligible_targets", [])):
			if raw_pt is Dictionary:
				var pt_id: String = str((raw_pt as Dictionary).get("id", ""))
				if pt_id != "":
					breach_sects[pt_id] = float((raw_pt as Dictionary).get("compact_breach", 0.0))
	var reg_by_grid: Dictionary = Dictionary(lens_d.get("regions_by_grid", {}))
	var seen_holders: Dictionary = {}
	for gid_k in reg_by_grid.keys():
		var hid_chk: String = str(Dictionary(reg_by_grid[gid_k]).get("holder_id", ""))
		if hid_chk != "" and not seen_holders.has(hid_chk):
			seen_holders[hid_chk] = true
			if not breach_sects.has(hid_chk):
				var pol_h: Dictionary = GameQuery.sect_politics_detail(session, hid_chk)
				var cb_v: float = float(pol_h.get("compact_breach", 0.0))
				var cb_thr: float = float(pol_h.get("compact_intervene_threshold", 1.0))
				if cb_v >= maxf(0.5, cb_thr * 0.75):
					breach_sects[hid_chk] = cb_v
	var own_col: Color = Color("#009E73") if cb_on else Color("#2E8B57")
	var ally_col: Color = Color("#56B4E9") if cb_on else Color("#2E6FA3")
	var war_col: Color = Color("#D55E00") if cb_on else Color("#A62626")
	var feud_col: Color = Color("#E69F00") if cb_on else Color("#C25E2A")
	var truce_col: Color = Color("#0072B2") if cb_on else Color("#5C8F8B")
	var breach_col: Color = Color("#CC79A7") if cb_on else Color("#8B3A8B")
	var peace_col: Color = Color("#7F9A8E") if cb_on else Color("#4C7266")
	var neutral_col := Color(0.76, 0.72, 0.60)
	for raw_r in provs:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var pid_i: int = int(r.get("id", 0))
		var grid_id: int = int(r.get("region", 0))
		var rg: Dictionary = Dictionary(reg_by_grid.get(grid_id, {}))
		var hid: String = str(rg.get("holder_id", ""))
		var hname: String = str(rg.get("holder_name", ""))
		var is_own: bool = hid != "" and hid == player_sect_id
		var is_at_war: bool = hid != "" and war_sects.has(hid)
		var is_ally: bool = hid != "" and ally_sects.has(hid)
		var is_feud: bool = hid != "" and feud_sects.has(hid)
		var is_truce: bool = hid != "" and truce_sects.has(hid)
		var is_breach: bool = hid != "" and breach_sects.has(hid)
		var base_c: Color = neutral_col
		var a_val: float = 0.18
		var state_line: String = ""
		if is_at_war:
			base_c = war_col
			a_val = 0.72
		elif is_breach:
			base_c = breach_col
			a_val = 0.64
			state_line = _tf(
				"ui.map.lens.state_compact_breach",
				"Compact Breach ({val})",
				{"val": "%.2f" % float(breach_sects[hid])}
			)
		elif is_own:
			base_c = own_col
			a_val = 0.56
			state_line = _tf("ui.map.lens.state_own_sect", "Own Sect territory")
		elif is_feud:
			base_c = feud_col
			a_val = 0.54
			state_line = _tf("ui.map.lens.state_feud", "Sect Feud / Rival")
		elif is_ally:
			base_c = ally_col
			a_val = 0.50
			state_line = _tf("ui.map.lens.state_ally", "Pact / Ally")
		elif is_truce:
			base_c = truce_col
			a_val = 0.46
			state_line = _tf(
				"ui.map.lens.state_truce",
				"Truce ({n}s left)",
				{"n": int(truce_sects[hid])}
			)
		elif hid != "":
			base_c = peace_col
			a_val = 0.36
		colours[pid_i] = Color(base_c, a_val)
		if is_own and is_at_war:
			borders[pid_i] = Color(own_col, 0.92)
		elif is_breach and is_at_war:
			borders[pid_i] = Color(breach_col, 0.92)
		var lines: Array = []
		if hname != "":
			lines.append(_tf("ui.map.lens.territory_of", "Territory: {sect}", {"sect": hname}))
		else:
			lines.append(_tf("ui.map.lens.unclaimed_territory", "Unclaimed frontier"))
		if state_line != "":
			lines.append(state_line)
		if is_at_war:
			for wl in Array(war_sects[hid]):
				lines.append(str(wl))
		if is_breach and is_at_war:
			lines.append(
				_tf(
					"ui.map.lens.state_compact_breach",
					"Compact Breach ({val})",
					{"val": "%.2f" % float(breach_sects[hid])}
				)
			)
		meta[pid_i] = {
			"title": str(r.get("name", "")),
			"fact": _tf("ui.map.lens.diplo_war_short", "Diplomatic / War"),
			"lines": lines,
		}
	# Add war-front rings on belligerent great-sect seats.
	for raw_hq in Array(lens_d.get("belligerent_hqs", [])):
		if not (raw_hq is Dictionary):
			continue
		var hq_d: Dictionary = raw_hq as Dictionary
		var t_arr: Array = Array(hq_d.get("tile", []))
		if t_arr.size() >= 2:
			markers.append(
				{
					"tile": Vector2i(int(t_arr[0]), int(t_arr[1])),
					"kind": "war",
					"label": str(hq_d.get("sect_name", hq_d.get("sect_id", ""))),
					"badge": _tf("ui.map.lens.badge_war", "WAR"),
					"ring_color": Color(war_col, 0.92),
					"color": Color(war_col, 0.24),
					"radius_px": 18.0,
				}
			)
	return {"colours": colours, "markers": markers, "meta": meta, "borders": borders}


func _build_market_auctions_lens(provs: Array, cb_on: bool) -> Dictionary:
	var colours: Dictionary = {}
	var markers: Array = []
	var meta: Dictionary = {}
	var trade_links: Array = []
	var cal: Dictionary = GameQuery.continental_auctions_view(session, _loc())
	var auc_by_place: Dictionary = {}
	for raw_a in Array(cal.get("auctions", [])):
		if not (raw_a is Dictionary):
			continue
		var ad: Dictionary = raw_a as Dictionary
		var apid: String = str(ad.get("place_id", ""))
		if apid != "":
			auc_by_place[apid] = ad
	var known: Array = GameQuery.known_places(session)
	var mkt_provs: Dictionary = {}  # continent_place_id -> {has_market, auction}
	var open_col: Color = Color("#009E73") if cb_on else Color("#C9962B")
	var ann_col: Color = Color("#E69F00") if cb_on else Color("#D4AF5A")
	var hub_col: Color = Color("#56B4E9") if cb_on else Color("#9D8247")
	var sev_col: Color = Color("#D55E00") if cb_on else Color("#C93A2B")
	var region_hub_tile: Dictionary = {}
	for raw_rg in GameQuery.regions(session):
		if raw_rg is Dictionary:
			var rgd: Dictionary = raw_rg as Dictionary
			var rid_r: String = str(rgd.get("id", ""))
			var ctr: Array = Array(rgd.get("centre", []))
			if rid_r != "" and ctr.size() >= 2:
				region_hub_tile[rid_r] = Vector2i(int(ctr[0]), int(ctr[1]))
	for raw_p in known:
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid_s: String = str(pd.get("id", ""))
		var cid_i: int = int(pd.get("continent_id", -1))
		var is_mkt: bool = bool(pd.get("market", false)) or str(pd.get("kind", "")) in ["market", "city", "great_seat"]
		var rid_p: String = str(pd.get("region_id", ""))
		var t_p: Variant = pd.get("tile", null)
		if is_mkt and rid_p != "" and t_p is Array and (t_p as Array).size() >= 2:
			region_hub_tile[rid_p] = Vector2i(int((t_p as Array)[0]), int((t_p as Array)[1]))
		var has_auc: bool = auc_by_place.has(pid_s)
		if cid_i >= 0 and (is_mkt or has_auc):
			mkt_provs[cid_i] = {
				"market": is_mkt,
				"auction": Dictionary(auc_by_place.get(pid_s, {})),
				"place": pd,
			}
		if has_auc:
			var ad: Dictionary = Dictionary(auc_by_place[pid_s])
			var t_v: Variant = pd.get("tile", null)
			var st_s: String = str(ad.get("status", ""))
			var until_s: int = int(ad.get("seasons_until_open", 0))
			var badge_txt: String = (
				_tf("ui.map.lens.badge_auction_open", "AUCTION OPEN")
				if st_s == "open"
				else _tf("ui.map.lens.badge_auction_in", "AUCTION {n}s", {"n": until_s})
			)
			if t_v is Vector2i or (t_v is Array and (t_v as Array).size() >= 2):
				var rc: Color = open_col if st_s == "open" else ann_col
				markers.append(
					{
						"tile": t_v,
						"kind": "auction",
						"label": str(ad.get("venue", pd.get("name", pid_s))),
						"badge": badge_txt,
						"ring_color": Color(rc, 0.94),
						"color": Color(rc, 0.24),
						"radius_px": 19.0 if st_s == "open" else 15.0,
					}
				)
	# Collect war-severed trade links from QueryEconomy (`GameQuery.economy_view`).
	var econ_d: Dictionary = GameQuery.economy_view(session)
	var market_tile: Dictionary = {}
	var market_reg_by_id: Dictionary = {}
	var severed_by_reg: Dictionary = {}
	for raw_m in Array(econ_d.get("markets", [])):
		if not (raw_m is Dictionary):
			continue
		var md: Dictionary = raw_m as Dictionary
		var mid_s: String = str(md.get("market_id", ""))
		var m_rid: String = str(md.get("region_id", ""))
		if mid_s != "" and m_rid != "":
			market_reg_by_id[mid_s] = m_rid
			if region_hub_tile.has(m_rid):
				market_tile[mid_s] = region_hub_tile[m_rid]
	var seen_pairs: Dictionary = {}
	for raw_m in Array(econ_d.get("markets", [])):
		if not (raw_m is Dictionary):
			continue
		var md: Dictionary = raw_m as Dictionary
		var mid_a: String = str(md.get("market_id", ""))
		var rid_a: String = str(md.get("region_id", ""))
		var sev_arr: Array = Array(md.get("war_severed_links", []))
		if not sev_arr.is_empty() and rid_a != "":
			severed_by_reg[rid_a] = int(severed_by_reg.get(rid_a, 0)) + sev_arr.size()
		for raw_sv in sev_arr:
			if not (raw_sv is Dictionary):
				continue
			var sv_lk: Dictionary = raw_sv as Dictionary
			var mid_b: String = str(sv_lk.get("other_market_id", ""))
			if mid_a == "" or mid_b == "" or not market_tile.has(mid_a) or not market_tile.has(mid_b):
				continue
			var pair_k: String = ("%s|%s" % [mid_a, mid_b]) if mid_a < mid_b else ("%s|%s" % [mid_b, mid_a])
			if seen_pairs.has(pair_k):
				continue
			seen_pairs[pair_k] = true
			trade_links.append(
				{
					"from_tile": market_tile[mid_a],
					"to_tile": market_tile[mid_b],
					"severed": true,
					"is_array": bool(sv_lk.get("is_array", false)),
					"from_name": str(md.get("region_name", mid_a)),
					"to_name": str(sv_lk.get("other_region_name", mid_b)),
					"color": Color(sev_col, 0.90),
				}
			)
	var reg_id_by_grid: Dictionary = {}
	for raw_rg in GameQuery.regions(session):
		if raw_rg is Dictionary:
			reg_id_by_grid[int((raw_rg as Dictionary).get("grid_id", 0))] = str((raw_rg as Dictionary).get("id", ""))
	for raw_r in provs:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var pid_i: int = int(r.get("id", 0))
		var r_rid: String = str(reg_id_by_grid.get(int(r.get("region", 0)), ""))
		var best_tier: int = 0  # 0=none, 1=hub, 2=announced auction, 3=open auction
		var lines: Array = []
		for raw_pl in Array(r.get("places", [])):
			var pcid: int = int((raw_pl as Dictionary).get("id", -1)) if raw_pl is Dictionary else int(raw_pl)
			if not mkt_provs.has(pcid):
				continue
			var info: Dictionary = Dictionary(mkt_provs[pcid])
			var ad: Dictionary = Dictionary(info.get("auction", {}))
			if not ad.is_empty():
				var st_a: String = str(ad.get("status", ""))
				best_tier = maxi(best_tier, 3 if st_a == "open" else 2)
				lines.append(
					_tf(
						"ui.map.lens.auction_line_open" if st_a == "open" else "ui.map.lens.auction_line_soon",
						"{venue}: Auction open now" if st_a == "open" else "{venue}: Auction in {n} seasons",
						{"venue": str(ad.get("venue", "")), "n": int(ad.get("seasons_until_open", 0))}
					)
				)
			elif bool(info.get("market", false)):
				best_tier = maxi(best_tier, 1)
				lines.append(
					_tf(
						"ui.map.lens.trade_hub_line",
						"Trade hub: {name}",
						{"name": str(Dictionary(info.get("place", {})).get("name", ""))}
					)
				)
		var sev_n: int = int(severed_by_reg.get(r_rid, 0))
		if sev_n > 0:
			lines.append(
				_tf(
					"ui.map.lens.war_severed_links_line",
					"{n} trade link(s) severed by war",
					{"n": sev_n}
				)
			)
		if best_tier == 3:
			colours[pid_i] = Color(open_col, 0.78)
		elif best_tier == 2:
			colours[pid_i] = Color(ann_col, 0.62)
		elif best_tier == 1:
			colours[pid_i] = Color(hub_col, 0.42)
		else:
			colours[pid_i] = Color(0.75, 0.72, 0.62, 0.14)
		meta[pid_i] = {
			"title": str(r.get("name", "")),
			"fact": _tf("ui.map.lens.market_auctions_short", "Market / Auctions"),
			"lines": lines if not lines.is_empty() else [_tf("ui.map.lens.no_active_market", "No active auctions or major trade hubs")],
		}
	return {"colours": colours, "markers": markers, "meta": meta, "trade_links": trade_links}


func _build_qi_danger_lens(provs: Array, cb_on: bool) -> Dictionary:
	var colours: Dictionary = {}
	var markers: Array = []
	var meta: Dictionary = {}
	var borders: Dictionary = {}
	var lens_d: Dictionary = GameQuery.qi_danger_lens(session)
	var bt_by_grid: Dictionary = Dictionary(lens_d.get("beast_tides_by_grid", {}))
	for gid_k in bt_by_grid.keys():
		var bt_e: Dictionary = Dictionary(bt_by_grid[gid_k])
		if not bool(bt_e.get("active", false)):
			continue
		var ctr: Array = Array(bt_e.get("centre", []))
		if ctr.size() >= 2:
			var bt_col: Color = Color("#D55E00") if cb_on else Color("#A62626")
			markers.append(
				{
					"tile": Vector2i(int(ctr[0]), int(ctr[1])),
					"kind": "beast_tide",
					"label": str(bt_e.get("region_name", bt_e.get("region_id", ""))),
					"badge": _tf("ui.map.lens.badge_beast_tide", "BEAST TIDE"),
					"ring_color": Color(bt_col, 0.94),
					"color": Color(bt_col, 0.25),
					"radius_px": 22.0,
				}
			)
	var qi_by_cid: Dictionary = Dictionary(lens_d.get("qi_by_continent_place", {}))
	var danger_by_cid: Dictionary = Dictionary(lens_d.get("danger_by_continent_place", {}))
	var root_match_by_cid: Dictionary = {}
	for raw_kp in GameQuery.known_places(session):
		if raw_kp is Dictionary:
			var kpd: Dictionary = raw_kp as Dictionary
			var kcid: int = int(kpd.get("continent_id", -1))
			if kcid >= 0 and kpd.has("land_match"):
				root_match_by_cid[kcid] = float(kpd.get("land_match", 0.0))
	var rich_qi_col: Color = Color("#009E73") if cb_on else Color("#2C8A6D")
	var mid_col := Color("#C9B472")
	var root_match_col: Color = Color("#56B4E9") if cb_on else Color("#3CA6D4")
	var warn_danger_col: Color = Color("#E69F00") if cb_on else Color("#D47B2A")
	var high_danger_col: Color = Color("#D55E00") if cb_on else Color("#A62626")
	for raw_r in provs:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var pid_i: int = int(r.get("id", 0))
		var grid_id: int = int(r.get("region", 0))
		var st: Dictionary = Dictionary(r.get("stats", {}))
		var qi_v: float = float(st.get("qi_density", st.get("density", 1.0)))
		var danger_v: int = int(st.get("danger", 1))
		var root_m: float = -1.0
		for raw_pl in Array(r.get("places", [])):
			var pcid: int = int((raw_pl as Dictionary).get("id", -1)) if raw_pl is Dictionary else int(raw_pl)
			if qi_by_cid.has(pcid):
				qi_v = maxf(qi_v, float(qi_by_cid[pcid]))
			if danger_by_cid.has(pcid):
				danger_v = maxi(danger_v, int(danger_by_cid[pcid]))
			if root_match_by_cid.has(pcid):
				root_m = maxf(root_m, float(root_match_by_cid[pcid]))
		var bt_d: Dictionary = Dictionary(bt_by_grid.get(grid_id, {}))
		var has_bt: bool = bool(bt_d.get("active", false))
		if has_bt:
			danger_v += int(bt_d.get("danger_bonus", 1))
		# Always encode Qi richness in the fill (never short-circuiting on danger >= 3!),
		# blend slight root-match radiance when aligned, and encode Danger independently on province borders!
		var qi_t: float = clampf((qi_v - 0.7) / 1.6, 0.0, 1.0)
		var fill_c: Color = mid_col.lerp(rich_qi_col, qi_t)
		var has_good_root: bool = root_m >= 0.65
		if has_good_root:
			fill_c = fill_c.lerp(root_match_col, clampf((root_m - 0.65) * 0.85, 0.0, 0.45))
		colours[pid_i] = Color(fill_c, 0.30 + qi_t * 0.36)
		if has_bt or danger_v >= 4:
			borders[pid_i] = Color(high_danger_col, 0.94)
		elif danger_v >= 3:
			borders[pid_i] = Color(warn_danger_col, 0.86)
		var lines: Array = [
			_tf("ui.map.lens.qi_density_line", "Ambient Qi: {qi}", {"qi": "%.2f" % qi_v}),
			_tf("ui.map.lens.danger_tier_line", "Danger tier: {danger}", {"danger": danger_v}),
		]
		if root_m >= 0.0:
			lines.append(
				_tf(
					"ui.map.lens.root_match_line",
					"Spiritual Root match: {pct}%",
					{"pct": roundi(clampf(root_m, 0.0, 2.0) * 100.0)}
				)
			)
		if has_bt:
			lines.append(
				_tf(
					"ui.map.lens.beast_tide_active_line",
					"Beast Tide active (x{mult} hazard)",
					{"mult": "%.1f" % float(bt_d.get("hazard_mult", 1.5))}
				)
			)
		meta[pid_i] = {
			"title": str(r.get("name", "")),
			"fact": _tf("ui.map.lens.qi_danger_short", "Qi Density / Danger"),
			"lines": lines,
			"qi_density": qi_v,
			"danger": danger_v,
			"root_match": root_m,
		}
	return {"colours": colours, "markers": markers, "meta": meta, "borders": borders}


func _mode_button_label(mode_key: String, fallback_raw: String) -> String:
	match mode_key:
		MapView.MODE_DIPLO_WAR:
			return _tf("ui.map.lens.btn_diplo_war", "War")
		MapView.MODE_MARKET_AUCTIONS:
			return _tf("ui.map.lens.btn_market_auctions", "Auctions")
		MapView.MODE_QI_DANGER:
			return _tf("ui.map.lens.btn_qi_danger", "Qi & Danger")
	return _t_dyn(fallback_raw)


func _update_mode_legend(mode: String) -> void:
	_W.clear(_mode_legend)
	if mode != "development" and mode != "goods" and not MapView.is_strategic_lens(mode):
		_mode_legend.visible = false
		return
	var row := _W.hbox(_mode_legend, 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cb_on: bool = _map.is_colourblind()
	if MapView.is_strategic_lens(mode):
		var hdr_txt: String = (
			_tf("ui.map.lens.diplo_war_short", "Diplomatic / War")
			if mode == MapView.MODE_DIPLO_WAR
			else (
				_tf("ui.map.lens.market_auctions_short", "Market / Auctions")
				if mode == MapView.MODE_MARKET_AUCTIONS
				else _tf("ui.map.lens.qi_danger_short", "Qi Density / Danger")
			)
		)
		_W.lbl(row, hdr_txt, 11, Color("#E8C87A")).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatches: Array = []
		if mode == MapView.MODE_DIPLO_WAR:
			swatches = [
				[Color("#009E73") if cb_on else Color("#2E8B57"), _tf("ui.map.lens.legend_own_sect", "Own Sect")],
				[Color("#56B4E9") if cb_on else Color("#2E6FA3"), _tf("ui.map.lens.legend_ally", "Pact / Ally")],
				[Color("#D55E00") if cb_on else Color("#A62626"), _tf("ui.map.lens.legend_at_war", "At War")],
				[Color("#E69F00") if cb_on else Color("#C25E2A"), _tf("ui.map.lens.legend_feud", "Feud")],
				[Color("#0072B2") if cb_on else Color("#5C8F8B"), _tf("ui.map.lens.legend_truce", "Truce")],
				[Color("#CC79A7") if cb_on else Color("#8B3A8B"), _tf("ui.map.lens.legend_breach", "Compact Breach")],
			]
		elif mode == MapView.MODE_MARKET_AUCTIONS:
			swatches = [
				[Color("#009E73") if cb_on else Color("#C9962B"), _tf("ui.map.lens.legend_auction_open", "Auction Open")],
				[Color("#E69F00") if cb_on else Color("#D4AF5A"), _tf("ui.map.lens.legend_auction_soon", "Announced")],
				[Color("#56B4E9") if cb_on else Color("#9D8247"), _tf("ui.map.lens.legend_trade_hub", "Trade Hub")],
				[Color("#D55E00") if cb_on else Color("#C93A2B"), _tf("ui.map.lens.legend_severed_link", "Severed Link")],
			]
		else:
			swatches = [
				[Color("#009E73") if cb_on else Color("#2C8A6D"), _tf("ui.map.lens.legend_rich_qi", "Rich Qi (Fill)")],
				[Color("#56B4E9") if cb_on else Color("#3CA6D4"), _tf("ui.map.lens.legend_root_match", "Root Match")],
				[Color("#D55E00") if cb_on else Color("#A62626"), _tf("ui.map.lens.legend_danger_tide", "High Danger (Border)")],
			]
		for sw in swatches:
			var item := _W.hbox(row, 4)
			item.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_W.ctl(
				_W.panel(item, _W.sb(sw[0] as Color, Color("#C9A25A", 0.78), 1, 2)),
				{"min": Vector2(10, 10), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
			)
			_W.lbl(item, str(sw[1]), 11, Color("#E8D9B5")).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mode_legend.visible = not (_full != null and _full.visible and not _full.is_exiting())
		return
	_W.lbl(row, _t("ui.map.dev" if mode == "development" else "ui.map.goods"), 11, Color("#E8C87A")).mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)
	if mode == "development":
		_W.lbl(row, _t("ui.map.low"), 11, Color("#E8D9B5")).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var grad := Control.new()
		grad.name = "DevGradientBar"
		_W.ctl(grad, {"min": Vector2(68, 10), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		grad.draw.connect(
			func():
				var sw: float = grad.size.x / 16.0
				for i in 16:
					grad.draw_rect(
						Rect2(Vector2(float(i) * sw, 0.0), Vector2(ceilf(sw), grad.size.y)),
						Color(0.96, 0.9, 0.72).lerp(Color(0.62, 0.12, 0.08), sqrt(float(i) / 15.0))
					)
				grad.draw_rect(Rect2(Vector2.ZERO, grad.size), Color("#C9A25A", 0.85), false, 1.0)
		)
		row.add_child(grad)
		_W.lbl(row, _t("ui.map.high"), 11, Color("#E8D9B5")).mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		var gpal: Dictionary = MapView.goods_palette(_map.is_colourblind())
		var tint_note: String = _t("ui.map.legend_goods_tint_note")
		for entry in [
			["herb", "ui.map.herbs", "class_herb1.png", "ui.map.legend_goods_herb_summary"],
			["ore", "ui.map.ore", "class_ore1.png", "ui.map.legend_goods_ore_summary"],
			["beast", "ui.map.beasts", "class_beast1.png", "ui.map.legend_goods_beast_summary"],
			["special", "ui.map.specialties", "class_special1.png", "ui.map.legend_goods_special_summary"],
		]:
			var item := _W.hbox(row, 4, "LegendChip_" + entry[0])
			item.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_W.ctl(
				_W.panel(item, _W.sb(gpal[entry[0]] as Color, Color("#C9A25A", 0.78), 1, 2)),
				{"min": Vector2(10, 10), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
			)
			var gtex: Texture2D = MapView.good_icon_texture("res://assets/icons/trade_goods/" + entry[2])
			if gtex != null:
				_W.ctl(
					_W.tex_rect(
						item, gtex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LegendClassIcon"
					),
					{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
				)
			var lbl_t: String = _t(entry[1])
			_W.lbl(item, lbl_t, 11, Color("#E8D9B5")).mouse_filter = Control.MOUSE_FILTER_IGNORE
			TooltipLayer.set_tip(
				item, {"id": "legend_goods_" + entry[0], "title": lbl_t, "summary": _t(entry[3]), "lines": [tint_note]}
			)
	_mode_legend.visible = not (_full != null and _full.visible and not _full.is_exiting())


func _open_place_by_continent_id(cid: int) -> void:
	for p in _known_cache:
		if int(p.get("continent_id", -1)) == cid:
			_open_place_details(str(p.id))
			return


func _kind_name(kind: String, count: int) -> String:
	if kind == "people":
		return _t("ui.map.people_here") + " (%d)" % count
	var k: String = (
		{
			"market": "ui.map.market",
			"sect": "ui.map.sect",
			"work": "ui.map.missions_and_bounties",
			"explore": "ui.map.explore"
		}
		. get(kind, "")
	)
	return _t(k) if k != "" else kind


func _job_busy() -> bool:
	return _job.is_running() or (turn != null and turn.resolving)


func _busy() -> bool:
	return session == null or _job_busy()


func _on_place_clicked(place_id: String) -> void:
	if not _busy():
		_open_place_details(place_id, _map)


func _toggle_zoom() -> void:
	if _busy():
		return
	var here: Dictionary = GameQuery.here(session)
	_map.set_region_zoom(
		not _map.is_region_zoom(),
		(Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5)) if here.has("tile") else Vector2(-1, -1)
	)


func _on_bubble_pressed(kind: String, place_id: String) -> void:
	if _busy():
		return
	match kind:
		"player":
			_open_sheet_from(_portrait)
			return
		"abode":
			if _is_ended_playthrough():
				_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
				return
			_open_full("abode")
			return
		"refining":
			_open_full("refining", "tab:0|return:map")
			return
	var here: String = _here_id()
	if place_id != here:
		if _is_ended_playthrough():
			_open_place_details(place_id)
		else:
			_open_comparison(TurnController.FOCUS_TRAVEL, place_id)
		return
	match kind:
		"market":
			_sync_compact_windows(false)
			_open_market(here)
		"sect":
			_open_window("sect", "", "", _end_turn)
		"people":
			_sync_compact_windows(false)
			_open_people_here(here)
		"work":
			_open_comparison(TurnController.FOCUS_MISSION, "")
		"explore":
			_open_comparison(TurnController.FOCUS_EXPLORE, "")


func _open_market(place_id: String, section: String = "") -> void:
	_hide_legacy_people_list()
	_panel.close_panel()
	_places.close_panel()
	_open_window("market", place_id, section, _end_turn)


func _open_people_here(place_id: String) -> void:
	_hide_legacy_people_list()
	var people: Array = GameQuery.people_at(session, place_id)
	if people.size() == 1:
		_open_person(str(people[0].id), _end_turn)
		return
	var cards: Array = []
	for x in people:
		var pid: String = str(x.get("id", ""))
		var pv: Dictionary = GameQuery.person(session, pid)
		var pspec: Variant = pv.get("portrait", {})
		var sect_str: String = str(pv.get("sect", ""))
		var rank_str: String = str(pv.get("rank", ""))
		if sect_str != "" and rank_str != "":
			sect_str = "%s · %s" % [sect_str, rank_str]
		var is_met: bool = bool(pv.get("met", x.get("met", false)))
		var band: String = str(pv.get("band", "")).strip_edges()
		var entry := {
			"id": pid,
			"name": str(pv.get("name", x.get("name", ""))),
			"realm_label": str(pv.get("realm_label", x.get("realm_label", ""))),
			"sect": sect_str,
			"sect_id": str(pv.get("sect_id", "")),
			"met": is_met,
			"pinned": _pins != null and _pins.has(_world_key(), pid),
			"portrait":
			(
				PortraitPicker.texture_for(pspec as Dictionary)
				if (pspec is Dictionary and not (pspec as Dictionary).is_empty())
				else null
			)
		}
		if is_met:
			if band != "":
				entry["stance"] = band.substr(0, 1).to_upper() + band.substr(1)
			elif pv.has("attitude"):
				entry["attitude"] = int(pv.get("attitude", 0))
		cards.append(entry)
	_panel.open_people_here(
		{
			"title": _t("ui.map.people_here"),
			"place_name": str(GameQuery.place(session, place_id).get("name", "")),
			"locked": session.has_pending_event(),
			"people": cards
		},
		_end_turn
	)


func _hide_legacy_people_list() -> void:
	_people_list.visible = false
	_W.clear(_people_list)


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
	_panel.close_panel()
	_places.close_panel()
	_people_list.visible = false
	if bool(v.get("is_beast", false)) and session != null:
		for raw_b in Array(GameQuery.beasts(session, person_id).get("beasts", [])):
			if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == person_id:
				_open_window("beasts", person_id, "beasts", opener)
				return
	_open_window("character", person_id, "", opener)


func _person_open() -> bool:
	return _win.visible and _win.current() is CharacterWindow and (_win.current() as CharacterWindow).shows_other()


func _person_shown() -> String:
	return str(_win.current().view.get("id", "")) if _person_open() else ""


func _close_person() -> void:
	if _person_open():
		_win.close_panel()


func _open_practice_fight(person_id: String) -> void:
	if _busy():
		return
	var f: Dictionary = GameQuery.practice_fight(session, person_id)
	if not bool(f.get("ok", false)):
		_win.show_reply([str(f.get("reason", _t("ui.map.the_fight_could_not_run")))])
		return
	_mark_first_step_done("practice")
	_tips.close_all()
	_fight_person = person_id
	_win.close_panel()
	_open_fight_screen(f, _t("ui.map.practice_fight_a_preview_nothing_changes"))
	_update_hint_banner_visibility()


## Pure check (FP-19, Codex #03): true when FightPrepOverlay offers at least one interactive prep
## option (prep talismans, Combat Belt pills, R8 Dao prep choices, a charged slotted Phù Bảo,
## controllable Spirit Beasts / Insect Swarms, or selectable alternative formation presets).
## Keeps Blind encounters and single inert Plain Row fast.
static func has_any_prep_options(prep_ctx: Dictionary) -> bool:
	var sit: String = str(prep_ctx.get("situation", "foreseen")).strip_edges().to_lower()
	if sit == "blind":
		return false
	if not Array(prep_ctx.get("held_prep", [])).is_empty():
		return true
	if not Array(prep_ctx.get("held_belt_pills", [])).is_empty():
		return true
	var dao_prep: Dictionary = Dictionary(prep_ctx.get("dao_prep_choices", {}))
	if not Array(dao_prep.get("choices", [])).is_empty():
		return true
	var spb: Dictionary = Dictionary(prep_ctx.get("slotted_phu_bao", {}))
	if (
		not spb.is_empty()
		and (str(spb.get("item_id", "")) != "" or str(spb.get("name", "")) != "")
		and int(spb.get("charges", 0)) > 0
	):
		return true
	if sit == "" or sit == "foreseen":
		var comps: Dictionary = Dictionary(prep_ctx.get("companions", {}))
		for raw_b in Array(comps.get("beasts", [])):
			if raw_b is Dictionary and bool((raw_b as Dictionary).get("can_toggle", false)):
				return true
		for raw_sw in Array(comps.get("swarms", [])):
			if raw_sw is Dictionary:
				var swd: Dictionary = raw_sw as Dictionary
				var sw_cnt: int = int(swd.get("count", 0))
				var sw_dep: int = int(swd.get("deploy_count", 0))
				var sw_locked: bool = bool(swd.get("deploy_locked", false)) or str(swd.get("deploy_locked_reason_key", "")) != ""
				if (bool(swd.get("can_deploy", false)) and sw_cnt > 0 and not sw_locked) or (sw_dep > 0 and not bool(swd.get("dormant", false))):
					return true
		var selectable_presets: int = 0
		var has_selectable_non_plain: bool = false
		for raw_p in Array(prep_ctx.get("formation_presets", [])):
			if raw_p is Dictionary:
				var pd: Dictionary = raw_p as Dictionary
				if bool(pd.get("can_switch", false)) and bool(pd.get("can_select", true)):
					selectable_presets += 1
					if str(pd.get("id", "")) != "":
						has_selectable_non_plain = true
		if has_selectable_non_plain or selectable_presets > 1:
			return true
	return false


## Pure read-only foreseen fight odds computation for Spar / Challenge / Quest defeat stages / Pure-Arena duels
## (FP-19, Codex R15, Swarm P0-7). When [param pure_arena] is true, compiles both sides with `exclude_consumables: true`
## and `lay: false` via [method GameSession.preview_pure_arena_odds] so preview odds match
## `_run_nonlethal_fight_core_duel()` with `0.0%` drift.
static func _compute_foreseen_odds_for_enemy(
	sess: GameSession, enemy_id: String, situation: String = "foreseen", pure_arena: bool = false
) -> Dictionary:
	if sess == null or enemy_id == "":
		return {}
	if pure_arena:
		return sess.preview_pure_arena_odds(enemy_id)
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	var synth_ev := {
		"id": "prep_preview:%s:%s" % [sit, enemy_id],
		"situation": sit,
		"choices": [{"label": "Fight", "check": {"type": "combat", "enemy": enemy_id, "situation": sit}}],
	}
	var prev: Dictionary = Advisor.event_choice_preview(sess, synth_ev, 0)
	var fo: Dictionary = Dictionary(prev.get("fight_odds", {})).duplicate(true)
	if fo.is_empty():
		return {}
	if fo.has("chance") and float(fo.get("chance", -1.0)) >= 0.0 and not fo.has("p_hat"):
		fo["p_hat"] = float(fo.get("chance", 0.5))
	return fo


## Pure read-only foreseen fight odds preview for Spar / Challenge / Quest defeat stages (FP-19, Swarm P0-7).
func _foreseen_odds_for_enemy(enemy_id: String, situation: String = "foreseen", pure_arena: bool = false) -> Dictionary:
	return _compute_foreseen_odds_for_enemy(session, enemy_id, situation, pure_arena)


func _build_fight_prep_context(
	choice_idx: int,
	sit: String,
	odds_d: Dictionary,
	enemy_id: String = "",
	encounter_kind: String = "",
	pure_arena: bool = false
) -> Dictionary:
	var eff_kind: String = encounter_kind if encounter_kind != "" else "combat"
	var ctx: Dictionary = GameQuery.fight_prep_context(session, choice_idx, sit, odds_d, enemy_id, eff_kind)
	var is_pure: bool = pure_arena or eff_kind.strip_edges().to_lower() in ["tournament", "sect_head_trial"]
	if is_pure and not ctx.is_empty():
		ctx["pure_arena"] = true
		ctx["exclude_consumables"] = true
		ctx["lay"] = false
		var fp_d: Dictionary = Dictionary(ctx.get("fight_prep", {})).duplicate(true)
		fp_d["pure_arena"] = true
		fp_d["exclude_consumables"] = true
		fp_d["lay"] = false
		fp_d["phu_bao_armed"] = false
		fp_d.erase("offense_prep")
		fp_d.erase("defense_prep")
		fp_d["combat_belt_pill"] = {}
		fp_d["combat_belt_pills"] = []
		ctx["fight_prep"] = fp_d
		if ctx.get("formation_presets") is Array:
			var norm_presets: Array = []
			for raw_fp in ctx["formation_presets"] as Array:
				if raw_fp is Dictionary:
					var fp_item: Dictionary = (raw_fp as Dictionary).duplicate(true)
					fp_item["fuel"] = 0
					fp_item["fuel_cost"] = 0
					fp_item["affordable"] = true
					fp_item["lay"] = false
					fp_item["pure_arena"] = true
					norm_presets.append(fp_item)
				else:
					norm_presets.append(raw_fp)
			ctx["formation_presets"] = norm_presets
		elif ctx.get("formation_presets") is Dictionary:
			var fps_d: Dictionary = (ctx["formation_presets"] as Dictionary).duplicate(true)
			fps_d["fuel"] = 0
			fps_d["fuel_cost"] = 0
			fps_d["affordable"] = true
			fps_d["lay"] = false
			fps_d["pure_arena"] = true
			ctx["formation_presets"] = fps_d
	return ctx


func _request_prep_action_odds_preview(
	enemy_id: String, situation: String = "foreseen", pure_arena: bool = false
) -> void:
	if session == null or _busy() or enemy_id == "":
		return
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	_prep_odds_preview_token += 1
	_prep_odds_preview_active_token = _prep_odds_preview_token
	if _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds({}, true)
	var sess_ref: GameSession = session
	_job_kind = "prep_action_preview"
	_job.start(func() -> Dictionary: return _compute_foreseen_odds_for_enemy(sess_ref, enemy_id, sit, pure_arena))


func _on_prep_action_preview_done(out: Dictionary) -> void:
	var is_current: bool = _prep_odds_preview_active_token == _prep_odds_preview_token
	if is_current:
		_prep_action_last_odds = out.duplicate(true)
		if _fight != null and _fight.is_fight_prep_open() and not _pending_prep_action.is_empty():
			_fight.set_fight_prep_odds(out, false)
	elif _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds({}, false)
	if not _pending_fight_prep_cancel.is_empty():
		_prep_toggle_queue.clear()
		_fight_prep_edits_in_flight = false
		_sync_fight_prep_pending_edits()
		return
	if not _prep_toggle_queue.is_empty():
		var next_t: Dictionary = _prep_toggle_queue.pop_front()
		_on_fight_prep_changed(str(next_t.get("action", "")), next_t.get("params", null))
		return
	_sync_fight_prep_pending_edits()
	if not _pending_confirmed_prep_action.is_empty():
		var q_act: Dictionary = _pending_confirmed_prep_action.duplicate(true)
		_pending_confirmed_prep_action.clear()
		if session != null and not _job.is_running():
			_dispatch_pending_prep_action(q_act)


func _on_verb(person_id: String, verb_id: String, params: Dictionary = {}) -> void:
	if _busy() or person_id == "" or verb_id == "":
		return
	if _is_ended_playthrough():
		_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
		return
	if verb_id in ["spar", "challenge"] and _fight != null and not bool(params.get("_prep_confirmed", false)):
		var enc_kind: String = "spar" if verb_id == "spar" else "challenge"
		_prep_action_last_odds.clear()
		var prep_ctx: Dictionary = _build_fight_prep_context(-1, "foreseen", {}, person_id, enc_kind)
		_pending_prep_action = {
			"kind": "verb",
			"person_id": person_id,
			"enemy_id": person_id,
			"situation": "foreseen",
			"encounter_kind": enc_kind,
			"verb_id": verb_id,
			"params": params.duplicate(true),
		}
		_tips.close_all()
		_win.close_panel()
		_fight.open_fight_prep(prep_ctx)
		_request_prep_action_odds_preview(person_id, "foreseen")
		_screen_open_id += 1
		_refresh_onboarding_hint()
		return
	_dispatch_verb(person_id, verb_id, params)


## Snapshots the active locale's merged [code]npc_dialogue_lines[/code] overlay and pure-data
## [code]locale_opts[/code] on the UI thread before dispatching [method GameSession.interact] onto a
## worker thread (Codex P1-1): pre-resolves realm and NPC history strings into plain Dictionaries so
## zero UI-bound closures or [Loc] references are invoked off the main thread.
static func snapshot_interact_dialogue_opts(
	loc_svc: Loc, sess: GameSession, person_id: String, base_params: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = base_params.duplicate(true)
	out.erase("_prep_confirmed")
	if loc_svc == null:
		return out
	if not out.has("raw_lines"):
		var dlg_doc: Dictionary = loc_svc.load_overlay_document("npc_dialogue_lines")
		if not dlg_doc.is_empty():
			out["raw_lines"] = dlg_doc.duplicate(true)
	var raw_opts: Dictionary = loc_svc.dialogue_locale_opts()
	var realm_map: Dictionary = {}
	var raw_realm_fn: Variant = raw_opts.get("realm_resolver", Callable())
	var realm_count: int = GameQuery.realm_count(sess)
	if raw_realm_fn is Callable and (raw_realm_fn as Callable).is_valid():
		for ri in realm_count:
			var r_str: String = str((raw_realm_fn as Callable).call(ri, 0)).strip_edges()
			if r_str != "":
				realm_map[ri] = r_str
	var hist_map: Dictionary = {}
	var hist_fallback: String = ""
	var raw_hist_fn: Variant = raw_opts.get("history_resolver", Callable())
	if raw_hist_fn is Callable and (raw_hist_fn as Callable).is_valid() and sess != null and person_id != "":
		var last_ev: Dictionary = GameQuery.person_last_event(sess, person_id)
		if not last_ev.is_empty():
			var resolved_h: String = str((raw_hist_fn as Callable).call(last_ev)).strip_edges()
			if resolved_h != "":
				hist_fallback = resolved_h
				var ev_id: String = str(last_ev.get("id", "")).strip_edges()
				if ev_id != "":
					hist_map[ev_id] = resolved_h
	var pure_opts: Dictionary = {
		"locale": str(raw_opts.get("locale", loc_svc.active_locale())),
		"address_mode": str(raw_opts.get("address_mode", "")),
		"default_tokens": Dictionary(raw_opts.get("default_tokens", {})).duplicate(true),
		"fallback_empty": str(raw_opts.get("fallback_empty", "")),
	}
	if not realm_map.is_empty():
		pure_opts["realm_resolver"] = func(r_idx: int, _stage: int) -> String: return str(realm_map.get(r_idx, ""))
	if not hist_map.is_empty() or hist_fallback != "":
		pure_opts["history_resolver"] = func(ev: Dictionary) -> String:
			var eid: String = str(ev.get("id", "")).strip_edges()
			if eid != "" and hist_map.has(eid):
				return str(hist_map[eid])
			return hist_fallback if hist_fallback != "" else str(ev.get("text", ""))
	if out.get("locale_opts") is Dictionary:
		for k in (out["locale_opts"] as Dictionary):
			pure_opts[k] = (out["locale_opts"] as Dictionary)[k]
	out["locale_opts"] = pure_opts
	return out


func _dispatch_verb(person_id: String, verb_id: String, params: Dictionary = {}) -> void:
	if _busy() or person_id == "" or verb_id == "":
		return
	var clean_params: Dictionary = snapshot_interact_dialogue_opts(_loc(), session, person_id, params)
	_job_kind = "interact"
	_talk_target = person_id
	_talk_verb = verb_id
	_job.start(session.run.bind(session.interact.bind(person_id, verb_id, clean_params)))


func _on_interact_done(result: Dictionary) -> void:
	var lines: Array = Array(result.get("lines", []))
	if lines.is_empty() and str(result.get("reply", "")) != "":
		lines = [str(result.get("reply", ""))] + Array(result.get("effect_lines", []))
	_last_action_line = (
		("ok: " if bool(result.get("ok", false)) else "refused: ") + (str(lines[0]) if not lines.is_empty() else "")
	)
	var has_live_fight: bool = (
		result.has("fight_view")
		and result.fight_view is Dictionary
		and bool((result.fight_view as Dictionary).get("ok", false))
		and _fight != null
		and not bool(result.get("scene_started", false))
	)
	if has_live_fight:
		# FP-33: play live Spar/Challenge fight first without spoiling outcome in reply panel or jumping early to Succession.
		_pending_post_fight_interact = {
			"result": result.duplicate(true),
			"target": _talk_target,
			"verb": _talk_verb,
		}
		var sub_key: String = (
			"ui.map.challenge_duel_foreseen_fight"
			if _talk_verb == "challenge"
			else "ui.map.spar_non_lethal_foreseen_fight"
		)
		_tips.close_all()
		_fight_person = _talk_target
		_win.close_panel()
		_open_fight_screen(result.fight_view as Dictionary, _t(sub_key), true)
		_update_hint_banner_visibility()
		return
	_finish_interact_after_fight(result, _talk_target)


func _finish_interact_after_fight(result: Dictionary, target_id: String) -> void:
	var lines: Array = Array(result.get("lines", []))
	if lines.is_empty() and str(result.get("reply", "")) != "":
		lines = [str(result.get("reply", ""))] + Array(result.get("effect_lines", []))
	_refresh()
	if _audio != null and bool(result.get("ok", false)):
		_audio.on_action_result("interact", result)
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	if target_id != "":
		if not _person_open() or _person_shown() != target_id:
			_open_person(target_id, _end_turn)
		else:
			_win.refresh()
		_win.show_reply(lines)
	if bool(result.get("scene_started", false)) or session.has_pending_event() or session.has_pending_mercy():
		_show_event()


func _on_talk_done(result: Dictionary) -> void:
	_open_person(_talk_target, _end_turn)
	_win.refresh()
	_win.show_reply(Array(result.get("lines", [])))
	_refresh()
	consume_newly_earned_achievements(result)


func _open_comparison(preselect: String, travel_place: String) -> void:
	if _busy() or session.has_pending_event() or session.has_pending_mercy():
		return
	_close_context_menu()
	if _is_ended_playthrough():
		_toast_or_note(_t("ui.map.this_life_has_ended_actions_are_disabled_in"))
		return
	var fy: Dictionary = GameQuery.season_focus_yield(session)
	var tax_note: String = (
		_t("ui.map.yield_season_spent", {"p0": int(fy.get("pct", 100)), "p1": "%.2f" % float(fy.get("used", 0.0))})
		if float(fy.get("used", 0.0)) > 0.0
		else ""
	)
	var dest: String = travel_place if travel_place != "" else turn.destination_id
	# Recompute bottleneck years before building the Closed-Door card so draft title/pills never drift across seasons.
	var fp_cd_1y: Dictionary = Dictionary(
		Dictionary(GameQuery.focus_previews(session, {"travel_dest_id": dest, "closed_door_years": 1}).get("focuses", {})).get(
			"ClosedDoor", {}
		)
	)
	var bn_years: int = _estimate_years_to_bottleneck(fp_cd_1y)
	_draft_until_bottleneck = _closed_door_until_bottleneck and bn_years > 0
	_draft_closed_door_years = bn_years if _draft_until_bottleneck else turn.closed_door_years
	var fp_map: Dictionary = Dictionary(
		(
			GameQuery
			. focus_previews(
				session,
				{
					"travel_dest_id": dest,
					"Travel": {"dest_id": dest, "safe_roads": _travel_safe_roads},
					"closed_door_years": _draft_closed_door_years,
					"retreat_recipe_id": turn.retreat_recipe_id
				}
			)
			. get("focuses", {})
		)
	)
	var rb_of := func(fname: String) -> String: return str(Dictionary(fp_map.get(fname, {})).get("risk_band", ""))
	var eg_of := func(fname: String) -> Dictionary: return Dictionary(Dictionary(fp_map.get(fname, {})).get("expected_gain", {})).duplicate(true)
	var cost_of := func(fname: String) -> Dictionary: return Dictionary(Dictionary(fp_map.get(fname, {})).get("cost", {})).duplicate(true)
	var opts: Array = [
		{
			"id": TurnController.FOCUS_CULTIVATE,
			"label": _t("ui.map.cultivate"),
			"note": _t("ui.map.one_season_here") + tax_note,
			"enabled": true,
			"risk_band": rb_of.call("Cultivate"),
			"expected_gain": eg_of.call("Cultivate"),
			"cost": cost_of.call("Cultivate"),
		},
		{
			"id": TurnController.FOCUS_EXPLORE,
			"label": _t("ui.map.explore"),
			"note": _t("ui.map.search_this_place_for_a_season") + tax_note,
			"enabled": true,
			"risk_band": rb_of.call("Explore"),
			"expected_gain": eg_of.call("Explore"),
			"cost": cost_of.call("Explore"),
		},
		{
			"id": TurnController.FOCUS_MISSION,
			"label": _t("ui.map.mission"),
			"note": _t("ui.map.a_mission_or_bounty_here") + tax_note,
			"enabled": Advisor.can_work_here(session),
			"risk_band": rb_of.call("Mission"),
			"expected_gain": eg_of.call("Mission"),
			"cost": cost_of.call("Mission"),
			"reason": _t("ui.map.no_work_here_go_to_your_sect_s_headquarters")
		},
	]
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
		var held_u_raw: Variant = tp_pouch.get("held_utilities", [])
		var held_suc_dia: int = 0
		var held_an_than: int = 0
		if held_u_raw is Dictionary:
			held_suc_dia = int((held_u_raw as Dictionary).get("suc_dia", 0))
			held_an_than = int((held_u_raw as Dictionary).get("an_than", 0))
		elif held_u_raw is Array:
			for u_item in (held_u_raw as Array):
				if u_item is Dictionary:
					var ud: Dictionary = u_item as Dictionary
					var utpl: String = str(ud.get("template", ud.get("id", "")))
					var uqty: int = int(ud.get("qty", ud.get("count", 1)))
					if utpl == "suc_dia":
						held_suc_dia += uqty
					elif utpl == "an_than":
						held_an_than += uqty
		var ut_raw: Variant = tp_pouch.get("utility_toggles", {})
		var tr_t_raw: Variant = (ut_raw as Dictionary).get("travel", {}) if ut_raw is Dictionary else {}
		var tr_t: Dictionary = tr_t_raw as Dictionary if tr_t_raw is Dictionary else {}
		var travel_eg: Dictionary = eg_of.call("Travel")
		var posture_tag: String = (
			_tf("ui.places.posture_safest", "Safest Roads")
			if _travel_safe_roads
			else _tf("ui.places.posture_fastest", "Fastest")
		)
		var travel_note_full: String = (
			("%s · %s" % [posture_tag, travel_note]) if travel_note != "" else posture_tag
		)
		var travel_opt := {
			"id": TurnController.FOCUS_TRAVEL + ":" + dest,
			"label": _t("ui.map.travel_to") + " " + str(rec.get("name", dest)),
			"note": travel_note_full,
			"enabled": true,
			"risk_band": rb_of.call("Travel"),
			"expected_gain": travel_eg,
			"cost": cost_of.call("Travel"),
			"seasons": float(travel_eg.get("base_seasons", rec.get("travel_seasons", 1.0))),
		}
		if held_suc_dia > 0 or held_an_than > 0:
			var tr_base_seasons: float = float(
				travel_eg.get("base_seasons", travel_eg.get("seasons", rec.get("travel_seasons", 1.5)))
			)
			var tr_base_stretches: int = int(
				travel_eg.get("base_stretches", travel_eg.get("stretches", rec.get("travel_stretches", 3)))
			)
			var tr_base_hazard_pct: float = float(
				travel_eg.get(
					"base_hazard_pct",
					(
						float(travel_eg.get("encounter_chance", 0.0)) * 100.0
						if travel_eg.has("encounter_chance")
						else float(rec.get("travel_hazard_pct", 25.0))
					)
				)
			)
			travel_opt["travel_talismans"] = {
				"held_suc_dia": held_suc_dia,
				"held_an_than": held_an_than,
				"suc_dia_on": bool(tr_t.get("suc_dia", false)),
				"an_than_on": bool(tr_t.get("an_than", false)),
				"is_teleport_array": bool(travel_eg.get("is_teleport_array", rec.get("teleport_array", false))),
				"base_seasons": tr_base_seasons,
				"base_stretches": tr_base_stretches,
				"base_hazard_pct": tr_base_hazard_pct,
				"locked": _has_blocking_event()
			}
		opts.append(travel_opt)
	var cd_prev: Dictionary = Dictionary(fp_map.get("ClosedDoor", {}))
	var ripe_prev: Dictionary = GameQuery.retreat_until_ripe_preview(session, turn.retreat_recipe_id)
	var ripe_ok: bool = bool(ripe_prev.get("ok", false))
	(
		opts
		. append_array(
			[
				_build_closed_door_option(cd_prev, _draft_closed_door_years, tax_note, _draft_until_bottleneck),
				{
					"id": TurnController.FOCUS_RETREAT_UNTIL_RIPE,
					"label": _t("ui.map.retreat_until_ripe"),
					"note":
					(
						_t(
							"ui.map.stepped_retreat_until_herbs_ripen_seasons",
							{"p0": int(ripe_prev.get("seasons_spent", 0))}
						)
						if ripe_ok
						else _t("ui.map.requires_planted_herbs_in_your_spirit_field")
					),
					"enabled": ripe_ok,
					"reason": str(ripe_prev.get("reason", _t("ui.map.no_ripening_herb_batch_planned_in_your_spiri"))),
					"risk_band": rb_of.call("RetreatUntilRipe"),
					"expected_gain": eg_of.call("RetreatUntilRipe"),
					"cost": cost_of.call("RetreatUntilRipe"),
					"retreat_wake_prefs": GameQuery.retreat_wake_prefs(session),
					"retreat_preview": ripe_prev
				},
				{
					"id": "draw_talisman_open",
					"label": _t("ui.map.draw_talismans"),
					"note": _t("ui.map.open_talisman_workshop_tab_1") + tax_note,
					"enabled": int(fy.get("pct", 100)) >= 50,
					"reason": _t("ui.map.requires_at_least_50_season_focus_remaining"),
					"risk_band": rb_of.call("Talisman")
				},
				{
					"id": "seal_phu_bao_open",
					"label": _t("ui.map.seal_talisman_treasure"),
					"note":
					_t(
						(
							"ui.map.open_talisman_workshop_tab_3_multi_season"
							if int(StateSnapshot.take(session).get("realm_index", 0)) >= 2
							else "ui.map.locked_below_core_formation_inspect_unlock_c"
						)
					),
					"enabled": true
				},
			]
		)
	)
	turn.window_open = true
	_comparison.open(
		opts,
		(
			(TurnController.FOCUS_TRAVEL + ":" + dest)
			if (preselect == TurnController.FOCUS_TRAVEL and dest != "")
			else preselect
		),
		turn.check_focus_reason
	)
	_attach_closed_door_duration_picker(bn_years)
	_update_hint_banner_visibility()
	_refresh_turn_button()


func _on_comparison_confirmed(option_id: String) -> void:
	_acknowledge_check_focus()
	_mark_first_step_done("focus")
	if option_id in ["draw_talisman_open", "seal_phu_bao_open"]:
		_on_comparison_closed()
		_open_full("talismans", "tab:0|return:map" if option_id == "draw_talisman_open" else "tab:2|return:map")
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
				_closed_door_until_bottleneck = _draft_until_bottleneck
				turn.choose_closed_door(_draft_closed_door_years)
			TurnController.FOCUS_RETREAT_UNTIL_RIPE:
				turn.choose_retreat_until_ripe(turn.retreat_recipe_id, turn.retreat_recipe_label)
			_:
				turn.choose_cultivate()
	_on_comparison_closed()


func _on_comparison_closed() -> void:
	if turn != null:
		_draft_closed_door_years = turn.closed_door_years
	_draft_until_bottleneck = _closed_door_until_bottleneck
	turn.window_open = false
	_update_hint_banner_visibility()
	_refresh()
	_end_turn.grab_focus()


func _try_end_turn() -> void:
	if session == null or _job.is_running():
		return
	if _is_ended_playthrough():
		_set_turn_note(_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo"))
		return
	var blk_k: String = str(session.pending_blocker().get("kind", "none"))
	if blk_k == "perk_pick":
		_open_perk_picker_if_pending(false)
		return
	if blk_k == "way_glimpse":
		_open_way_glimpse_if_pending(false)
		return
	if session.has_pending_mercy():
		_show_event()
		_set_turn_note(_t("ui.map.decide_whether_to_spare_or_kill_your_defeate"))
		return
	var g: Dictionary = turn.gate()
	var cd_sec: float = minf(0.25, float(_cfg.get("end_turn_cooldown", 0.25)))
	if g.ok and Time.get_ticks_msec() - _last_turn_msec < int(cd_sec * 1000.0):
		g = {"ok": false, "reason": _t("ui.map.too_soon_after_the_last_turn")}
	if not g.ok:
		if session.has_pending_event():
			_show_event()
		elif turn.check_focus_reason != "":
			_open_comparison(turn.focus, turn.destination_id)
		_set_turn_note(g.reason)
		return
	if turn.focus in [TurnController.FOCUS_CLOSED_DOOR, TurnController.FOCUS_RETREAT_UNTIL_RIPE]:
		var multi_aid: String = "closed_door" if turn.focus == TurnController.FOCUS_CLOSED_DOOR else "retreat_until_ripe"
		var multi_opts: Dictionary = (
			{"years": turn.closed_door_years}
			if turn.focus == TurnController.FOCUS_CLOSED_DOOR
			else {"recipe_id": turn.retreat_recipe_id}
		)
		if _maybe_confirm_time_action_preflight(multi_aid, multi_opts, func(): _start_multi_focus()):
			return
		_start_multi_focus()
		return
	var turn_pf_opts: Dictionary = (
		{"dest_id": turn.destination_id, "how": "ground", "safe_roads": turn.travel_safe_roads}
		if turn.focus == TurnController.FOCUS_TRAVEL
		else {}
	)
	if _maybe_confirm_time_action_preflight(
		turn.focus,
		turn_pf_opts,
		func():
			turn.resolving = true
			_tips.close_all()
			_refresh_turn_button()
			_job_kind = "end_turn"
			_job.start(turn.end_turn)
	):
		return
	turn.resolving = true
	_tips.close_all()
	_refresh_turn_button()
	_job_kind = "end_turn"
	_job.start(turn.end_turn)


func _on_turn_done(result: Dictionary) -> void:
	turn.resolving = false
	_pending_prep_choice_index = -1
	_pending_confirmed_prep_choice = -1
	_pending_prep_action.clear()
	_pending_confirmed_prep_action.clear()
	_pending_fight_prep_cancel.clear()
	_pending_post_clear_reopen_event = false
	_pending_post_clear_action.clear()
	_prep_action_last_odds.clear()
	_event_preview_override = {}
	_event_preview_event_key = ""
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
	_refresh_news_unread_badge()
	_audio.on_action_result("end_season", result)
	_maybe_trigger_breakthrough_stinger("end_season", result)
	_maybe_trigger_milestone_payoffs("end_season", result)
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
		lines.append_array(["", turn.fallback_note])
	var quiet_mode: String = str(_settings.value("quiet_season_mode")) if _settings != null else "toast"
	var has_blk: bool = (
		session.has_pending_event()
		or session.has_pending_mercy()
		or str(session.pending_blocker().get("kind", "none")) != "none"
	)
	var is_quiet: bool = TurnController.is_quiet_season_result(
		result, has_blk, not _season_gp_events.is_empty(), turn.fallback_note, _season_earned_achievements.size()
	)
	if quiet_mode == "toast" and is_quiet:
		var quiet_lines: Array = []
		for raw_l in lines:
			var s_ln: String = str(raw_l).strip_edges()
			if s_ln != "":
				quiet_lines.append(s_ln)
				if quiet_lines.size() >= 2:
					break
		if quiet_lines.is_empty():
			quiet_lines.append(_t("ui.map.the_season_ends"))
		_toast_stack.push_quiet_season_summary(quiet_lines, "season", "sym_time")
		_end_turn.grab_focus()
	else:
		_centre_summary(_t("ui.map.the_season_ends"), _append_season_achievement_echo(lines))
	if bool(result.get("ok", false)) and not _is_ended_playthrough():
		_maybe_periodic_autosave()


func _centre_summary(title: String, lines: Array, outcome_meta: Dictionary = {}) -> void:
	_close_context_menu()
	_tips.close_all()
	turn.window_open = true
	_summary_pending_event = session.has_pending_event() or session.has_pending_mercy()
	_centre.show_summary(title, lines, outcome_meta)
	_attach_summary_gp_links(_season_gp_events)
	_update_hint_banner_visibility()
	_refresh_turn_button()


func _on_centre_closed() -> void:
	turn.window_open = false
	_update_hint_banner_visibility()
	if not session.has_pending_event():
		_event_preview_override = {}
		_event_preview_event_key = ""
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse" and _open_way_glimpse_if_pending(false):
		return
	if _summary_pending_event or session.has_pending_event() or session.has_pending_mercy():
		_summary_pending_event = false
		_show_event()
		return
	_refresh()
	_end_turn.grab_focus()


static func _event_identity_key(ev: Dictionary) -> String:
	if ev.is_empty():
		return ""
	return "%s|%s|%s|%s" % [
		str(ev.get("id", "")),
		str(ev.get("template_id", "")),
		str(ev.get("npc_id", "")),
		str(ev.get("title", "")),
	]


func _show_event() -> void:
	if not session.has_pending_event() and not session.has_pending_mercy():
		_event_preview_override = {}
		_event_preview_event_key = ""
		return
	_close_context_menu()
	turn.window_open = true
	var ev: Dictionary = {}
	if session.has_pending_event():
		var ev_probe: Dictionary = GameQuery.pending_event(session)
		var ev_key: String = _event_identity_key(ev_probe)
		if ev_key != _event_preview_event_key:
			_event_preview_override = {}
			_event_preview_event_key = ev_key
		ev = ev_probe if _event_preview_override.is_empty() else GameQuery.pending_event(session, _event_preview_override)
	else:
		_event_preview_override = {}
		_event_preview_event_key = ""
		ev = GameQuery.pending_event(session)
	var odds: Array = []
	if session.has_pending_event():
		for i in Array(ev.get("choices", [])).size():
			odds.append(Advisor.choice_odds(session, i, _event_preview_override))
	_current_event_view = ev.duplicate(true)
	_current_event_odds = odds.duplicate(true)
	_centre.show_event(ev, odds)
	_update_hint_banner_visibility()
	_audio.play_sfx("event_open")
	if session.has_pending_event():
		_apply_guidance_event_card(ev, odds)
		_attach_event_talisman_bar(ev, GameQuery.talisman_pouch(session))
	else:
		_centre.clear_external_bars()
	_centre.refresh_focus_trap()
	_centre.queue_fit_height()
	_refresh_turn_button()


## Attaches opt-in (`OFF` default) `than_hanh` / `an_than` Event Card talisman toggles onto `_centre`
## (explicitly allowed in-context during blocking events under Look-only lock; AC-4).
func _attach_event_talisman_bar(ev: Dictionary, pouch: Dictionary) -> void:
	_clear_event_talisman_bar()
	var held_u: Dictionary = {}
	var raw_hu: Variant = pouch.get("held_utilities", {})
	if raw_hu is Dictionary:
		held_u = raw_hu as Dictionary
	elif raw_hu is Array:
		for raw_item in raw_hu as Array:
			if raw_item is Dictionary:
				var tid_u: String = str((raw_item as Dictionary).get("template", ""))
				if tid_u != "":
					held_u[tid_u] = int(held_u.get(tid_u, 0)) + int((raw_item as Dictionary).get("qty", 0))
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
	var col := _W.panel_vbox(
		host, Illustrated.box(Color("#E5D7B4"), Color("#B08D57"), 1, 6.0, 2), 4, "EventTalismanBar"
	)
	_W.lbl(col, _t("ui.map.event_talismans_opt_in_allowed_in_context"), 11, null, false, &"RowLabel")
	var row := _W.hflow(col, 8)
	for spec in [
		[
			"than_hanh",
			held_th,
			"ui.map.than_hanh_phu_flee_check",
			"ui.map.than_hanh_phu_event_flee",
			"ui.map.allowed_in_context_while_an_event_waits_boos"
		],
		[
			"an_than",
			held_at,
			"ui.map.an_than_phu_calming_check",
			"ui.map.an_than_phu_event_calming",
			"ui.map.allowed_in_context_while_an_event_waits_boos_2"
		]
	]:
		if int(spec[1]) <= 0:
			continue
		var tid: String = spec[0]
		var cnt: int = spec[1]
		var chk := CheckButton.new()
		chk.name = "EventToggle_" + tid
		chk.text = _t(spec[2], {"p0": cnt})
		chk.button_pressed = bool(ev_t.get(tid, false))
		chk.add_theme_color_override(&"font_color", Illustrated.BONE)
		for ck in [&"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color"]:
			chk.add_theme_color_override(ck, Color("#F4E5C0"))
		TooltipLayer.set_tip(
			chk,
			{"title": _t(spec[3]), "fact": _t("ui.map.opt_in_default_off_owned", {"p0": cnt}), "summary": _t(spec[4])}
		)
		chk.toggled.connect(func(on: bool): _on_event_talisman_toggled(tid, on))
		row.add_child(chk)


func _clear_event_talisman_bar() -> void:
	var old: Node = _centre.find_child("EventTalismanBar", true, false)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()


func _clear_event_prep_override_bar() -> void:
	var old: Node = _centre.find_child("EventPrepOverrideBar", true, false)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()


func _on_event_talisman_toggled(template_id: String, on: bool) -> void:
	if not _busy():
		_on_window_action(
			"event", "toggle_utility_talisman", [{"context": "event", "template_id": template_id, "on": on}]
		)


func _on_travel_talisman_toggled(template_id: String, on: bool) -> void:
	if not _busy():
		_on_window_action(
			"travel", "toggle_utility_talisman", [{"context": "travel", "template_id": template_id, "on": on}]
		)


## Autopsy jump from FightScreen (`T1-02`): closes the fight replay and opens CharacterWindow on the Fight tab
## focused directly on [param art_id]'s guard editor when available.
func _on_fight_loadout_edit_requested(art_id: String) -> void:
	if _fight != null and _fight.visible:
		_fight.close_screen()
	_open_window("character", "", "", _end_turn)
	if _win != null and _win.current() != null:
		var cw: GameWindow = _win.current()
		if art_id != "" and cw.has_method("focus_art_guard"):
			cw.call("focus_art_guard", art_id)
		elif cw.has_method("open_tab"):
			cw.call("open_tab", "combat")


func _open_sample_spar(bucket: String = "typical", opts: Dictionary = {}) -> void:
	if _busy() or session == null:
		return
	var f: Dictionary = GameQuery.watch_sample_spar(session, bucket, opts)
	if not bool(f.get("ok", false)):
		var msg: String = str(f.get("reason", _t("ui.map.the_fight_could_not_run")))
		_win.show_reply([msg])
		_full.show_reply([msg])
		return
	_mark_first_step_done("practice")
	_tips.close_all()
	_fight_person = ""
	_win.close_panel()
	var sub_txt: String = _tf(
		"ui.fight.sample_spar_subtitle",
		"Sample Spar vs Reference ({bucket}) — preview only, nothing changes",
		{"bucket": bucket}
	)
	_open_fight_screen(f, sub_txt)
	_update_hint_banner_visibility()


func _cancel_prep_odds_debounce() -> void:
	_prep_odds_pending_choice_idx = -1
	_prep_odds_pending_enemy_id = ""
	_prep_odds_pending_situation = "foreseen"
	_prep_odds_pending_pure_arena = false
	if _prep_odds_debounce_timer != null and is_instance_valid(_prep_odds_debounce_timer):
		_prep_odds_debounce_timer.stop()


func _has_pending_prep_edits() -> bool:
	return not _prep_toggle_queue.is_empty() or _fight_prep_edits_in_flight


func _sync_fight_prep_pending_edits() -> void:
	if _fight != null and _fight.has_method("set_prep_pending_edits"):
		_fight.call("set_prep_pending_edits", _has_pending_prep_edits())


## Coalesces rapid War Room toggle clicks behind a 250ms debounce timer (`T1-02`) so inline toggles stay responsive
## without serially locking every button on each individual click.
func _schedule_debounced_fight_prep_odds_refresh(
	choice_idx: int, enemy_id: String, situation: String = "foreseen", pure_arena: bool = false
) -> void:
	_prep_odds_pending_choice_idx = choice_idx
	_prep_odds_pending_enemy_id = enemy_id
	_prep_odds_pending_situation = situation if situation != "" else "foreseen"
	_prep_odds_pending_pure_arena = pure_arena
	if _prep_odds_debounce_timer != null and is_instance_valid(_prep_odds_debounce_timer) and is_inside_tree():
		_prep_odds_debounce_timer.stop()
		_prep_odds_debounce_timer.wait_time = WAR_ROOM_ODDS_DEBOUNCE_SEC
		_prep_odds_debounce_timer.start()
	else:
		_on_prep_odds_debounce_timeout()


func _on_prep_odds_debounce_timeout() -> void:
	if session == null or _fight == null or not _fight.is_fight_prep_open():
		return
	if _busy() or not _prep_toggle_queue.is_empty():
		if _prep_odds_debounce_timer != null and is_instance_valid(_prep_odds_debounce_timer) and is_inside_tree():
			_prep_odds_debounce_timer.start(WAR_ROOM_ODDS_DEBOUNCE_SEC)
		return
	var c_idx: int = _prep_odds_pending_choice_idx
	var e_id: String = _prep_odds_pending_enemy_id
	var sit: String = _prep_odds_pending_situation
	var pure_a: bool = _prep_odds_pending_pure_arena
	_prep_odds_pending_choice_idx = -1
	_prep_odds_pending_enemy_id = ""
	_prep_odds_pending_pure_arena = false
	if c_idx >= 0:
		_request_event_preview_recompute(c_idx)
	elif e_id != "":
		_request_prep_action_odds_preview(e_id, sit, pure_a)


func _on_fight_prep_changed(action: String, params: Variant) -> void:
	if session == null:
		return
	_cancel_prep_odds_debounce()
	if _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds({}, true)
	_fight_prep_edits_in_flight = true
	if _busy():
		# Coalesce rapid toggle clicks while a fast inline toggle job is finishing instead of dropping clicks.
		_prep_toggle_queue.append({"action": action, "params": params})
		_sync_fight_prep_pending_edits()
		return
	_sync_fight_prep_pending_edits()
	match action:
		"set_fight_prep_beast_active":
			var bp: Dictionary = params as Dictionary if params is Dictionary else {}
			_fight_prep_inline_action = action
			_job_kind = "fight_prep_inline"
			_job.start(
				session.run.bind(
					session.set_fight_prep_beast_active.bind(
						str(bp.get("beast_id", "")), bool(bp.get("active", false))
					)
				)
			)
			return
		"set_fight_prep_colony_deploy":
			var cp: Dictionary = params as Dictionary if params is Dictionary else {}
			_fight_prep_inline_action = action
			_job_kind = "fight_prep_inline"
			_job.start(
				session.run.bind(
					session.set_fight_prep_colony_deploy.bind(
						str(cp.get("colony_id", "")), int(cp.get("count", 0))
					)
				)
			)
			return
		"set_diagram_preset":
			var slot: String = "foreseen"
			var diag_id: String = ""
			var lay_opt: Variant = null
			if params is Dictionary:
				var dp: Dictionary = params as Dictionary
				slot = str(dp.get("slot", "foreseen"))
				if not dp.has("preset_id") and not dp.has("diagram_id") and not dp.has("id"):
					push_warning("set_diagram_preset rejected: missing preset_id / diagram_id / id key")
					_finish_fight_prep_edit(action, {"ok": false}, false)
					return
				diag_id = str(dp.get("preset_id", dp.get("diagram_id", dp.get("id", ""))))
				if dp.has("lay"):
					lay_opt = dp["lay"]
			elif params is String:
				diag_id = str(params)
			else:
				push_warning("set_diagram_preset rejected: invalid params")
				_finish_fight_prep_edit(action, {"ok": false}, false)
				return
			_fight_prep_inline_action = action
			_job_kind = "fight_prep_inline"
			_job.start(session.run.bind(session.set_diagram_preset.bind(slot, diag_id, lay_opt)))
			return
	_on_window_action("fight_prep", action, [params])


func _on_fight_prep_inline_done(result: Dictionary) -> void:
	var act: String = _fight_prep_inline_action
	_fight_prep_inline_action = ""
	_after_inline_fight_prep_toggle(act, result)


func _has_transient_fight_prep() -> bool:
	if session == null:
		return false
	var pouch: Dictionary = GameQuery.talisman_pouch(session)
	var fp: Dictionary = Dictionary(pouch.get("fight_prep", {}))
	if bool(fp.get("phu_bao_armed", false)):
		return true
	for dk in ["offense_prep", "defense_prep", "combat_belt_pill", "beast_active", "deploy_overrides"]:
		var v: Variant = fp.get(dk, null)
		if v is Dictionary and not (v as Dictionary).is_empty():
			return true
	var pills: Variant = fp.get("combat_belt_pills", null)
	if pills is Array and not (pills as Array).is_empty():
		return true
	var dpc: Dictionary = Dictionary(pouch.get("dao_prep_choices", {}))
	for raw_sp in Array(dpc.get("choices", [])):
		if not (raw_sp is Dictionary):
			continue
		var sp: Dictionary = raw_sp as Dictionary
		var baseline: Variant = sp.get("preset_value") if sp.get("preset_value") != null else sp.get("default")
		if sp.get("current_value") != baseline:
			return true
	return false


func _clear_fight_prep_async() -> void:
	if session == null:
		return
	if _job.is_running() or _job_kind != "":
		_pending_clear_fight_prep = true
		return
	if not _has_transient_fight_prep():
		_pending_clear_fight_prep = false
		return
	_pending_clear_fight_prep = false
	_job_kind = "clear_fight_prep"
	_job.start(session.run.bind(session.clear_fight_prep))


func _on_clear_fight_prep_done(_result: Dictionary) -> void:
	if _pending_post_clear_reopen_event:
		_start_reopen_event_previews_or_show()
		return
	if not _pending_post_clear_action.is_empty():
		var canceled_act: Dictionary = _pending_post_clear_action.duplicate(true)
		_pending_post_clear_action.clear()
		_finish_action_prep_cancel(canceled_act)
		return
	_refresh()


func _complete_fight_prep_cancel(req: Dictionary) -> void:
	var kind_s: String = str(req.get("kind", ""))
	if kind_s == "choice":
		_pending_post_clear_reopen_event = true
		if session != null and _has_transient_fight_prep():
			_clear_fight_prep_async()
			return
		_start_reopen_event_previews_or_show()
		return
	if kind_s == "action":
		var canceled_act: Dictionary = Dictionary(req.get("act", {})).duplicate(true)
		if session != null and _has_transient_fight_prep():
			_pending_post_clear_action = canceled_act
			_clear_fight_prep_async()
			return
		_finish_action_prep_cancel(canceled_act)


func _finish_action_prep_cancel(canceled_act: Dictionary) -> void:
	_refresh()
	if session != null and not _busy():
		var ck: String = str(canceled_act.get("kind", ""))
		if ck == "quest_start_stage":
			_open_window("quests")
		elif ck == "verb" and str(canceled_act.get("person_id", "")) != "":
			_open_person(str(canceled_act.get("person_id", "")), _end_turn)


func _start_reopen_event_previews_or_show() -> void:
	if session == null:
		_pending_post_clear_reopen_event = false
		return
	if session.has_pending_event():
		_job_kind = "reopen_event_previews"
		_job.start(session.precompute_pending_event_previews_job(_event_preview_override))
		return
	_pending_post_clear_reopen_event = false
	_refresh()
	if session.has_pending_mercy():
		_show_event()


func _on_reopen_event_previews_done(_out: Dictionary) -> void:
	_pending_post_clear_reopen_event = false
	_refresh()
	if session != null and (session.has_pending_event() or session.has_pending_mercy()):
		_show_event()


func _start_benchmark_job(samples: int, target: String) -> void:
	if session == null or _job.is_running() or _job_kind != "":
		return
	var n: int = maxi(1, samples)
	_benchmark_target = target
	if target == "dao_do" and _dao_do_screen != null and is_instance_valid(_dao_do_screen):
		_dao_do_screen.set_benchmark_busy(true)
	else:
		var cw_b: CharacterWindow = _win.window("character") as CharacterWindow
		if cw_b != null and is_instance_valid(cw_b):
			cw_b.set_benchmark_busy(true)
	_job_kind = "benchmark_vs_reference"
	_job.start(func() -> Dictionary: return GameQuery.benchmark_vs_reference(session, n))


func _on_benchmark_done(out: Dictionary) -> void:
	var tgt: String = _benchmark_target
	_benchmark_target = ""
	if _dao_do_screen != null and is_instance_valid(_dao_do_screen):
		_dao_do_screen.set_benchmark_busy(false)
	var cw_b: CharacterWindow = _win.window("character") as CharacterWindow
	if cw_b != null and is_instance_valid(cw_b):
		cw_b.set_benchmark_busy(false)
	if tgt == "dao_do":
		if _dao_do_screen != null and is_instance_valid(_dao_do_screen):
			_dao_do_screen.show_benchmark_result(out)
	elif cw_b != null and is_instance_valid(cw_b):
		cw_b.show_benchmark_result(out)


func _flush_deferred_async_jobs() -> void:
	if session == null or _job.is_running() or _job_kind != "":
		return
	if not _pending_fight_prep_cancel.is_empty():
		var cancel_req: Dictionary = _pending_fight_prep_cancel.duplicate(true)
		_pending_fight_prep_cancel.clear()
		_complete_fight_prep_cancel(cancel_req)
		return
	if _pending_clear_fight_prep:
		_clear_fight_prep_async()
		return
	if not _pending_retreat_wake_prefs.is_empty():
		var batch: Dictionary = _pending_retreat_wake_prefs.duplicate(true)
		_pending_retreat_wake_prefs.clear()
		_job_kind = "retreat_wake_prefs"
		_job.start(session.run.bind(session.set_retreat_wake_prefs.bind(batch)))


func _after_inline_fight_prep_toggle(action: String, result: Dictionary) -> void:
	_finish_fight_prep_edit(action, result, true)


## Unified War Room preparation completion & queue-draining handler (`F-P1-1`, `Codex NEW-P1-01`).
## Routes every `_FIGHT_PREP_ACTIONS` completion (inline worker AND `_on_window_action`, on success,
## refusal, or cancellation) through one path so `_fight_prep_edits_in_flight` always clears,
## `_prep_toggle_queue` drains completely BEFORE deferred confirmation, and `pure_arena` survives refreshes.
func _finish_fight_prep_edit(_action: String, result: Dictionary, toast_on_refusal: bool = true) -> void:
	if _fight != null:
		_fight.set_fight_prep_busy(false)
	var ok_r: bool = bool(result.get("ok", false))
	if toast_on_refusal and not ok_r:
		var err_s: String = _localize_action_line(result, _t("ui.map.action_refused"))
		if _toast_stack != null:
			_toast_stack.push_toast({"text": err_s, "kind": "warning"})
	if not _pending_fight_prep_cancel.is_empty():
		_prep_toggle_queue.clear()
		_fight_prep_edits_in_flight = false
		_sync_fight_prep_pending_edits()
		return
	# Always drain ALL queued preparation edits BEFORE dispatching any deferred confirmation (Codex NEW-P1-01).
	if not _prep_toggle_queue.is_empty():
		var next_t: Dictionary = _prep_toggle_queue.pop_front()
		_on_fight_prep_changed(str(next_t.get("action", "")), next_t.get("params", null))
		return
	_fight_prep_edits_in_flight = false
	_sync_fight_prep_pending_edits()
	if _pending_confirmed_prep_choice >= 0:
		var q_prep_idx: int = _pending_confirmed_prep_choice
		_pending_confirmed_prep_choice = -1
		if session != null and session.has_pending_event() and not _job.is_running():
			_dispatch_event_choice(q_prep_idx)
			return
	if not _pending_confirmed_prep_action.is_empty():
		var q_prep_act: Dictionary = _pending_confirmed_prep_action.duplicate(true)
		_pending_confirmed_prep_action.clear()
		if session != null and not _job.is_running():
			_dispatch_pending_prep_action(q_prep_act)
			return
	if _fight != null and _fight.is_fight_prep_open():
		_refresh_open_fight_prep()
		if _pending_prep_choice_index >= 0:
			_schedule_debounced_fight_prep_odds_refresh(_pending_prep_choice_index, "", "foreseen")
		elif not _pending_prep_action.is_empty():
			var act_eid: String = str(_pending_prep_action.get("enemy_id", ""))
			if act_eid != "":
				var act_pure: bool = (
					bool(_pending_prep_action.get("pure_arena", false))
					or str(_pending_prep_action.get("encounter_kind", "")) in ["tournament", "sect_head_trial"]
				)
				_schedule_debounced_fight_prep_odds_refresh(
					-1, act_eid, str(_pending_prep_action.get("situation", "foreseen")), act_pure
				)


func _refresh_open_fight_prep() -> void:
	if _fight == null or not _fight.is_fight_prep_open() or session == null:
		return
	var choice_idx: int = _pending_prep_choice_index
	var sit: String = str(_pending_prep_action.get("situation", "foreseen")) if choice_idx < 0 else "foreseen"
	var enemy_override: String = str(_pending_prep_action.get("enemy_id", "")) if choice_idx < 0 else ""
	var enc_kind: String = str(_pending_prep_action.get("encounter_kind", "")) if choice_idx < 0 else ""
	var is_pure_arena: bool = (
		choice_idx < 0
		and (
			bool(_pending_prep_action.get("pure_arena", false))
			or enc_kind in ["tournament", "sect_head_trial"]
		)
	)
	var odds_d: Dictionary = {}
	if choice_idx >= 0:
		var ci: Dictionary = GameQuery.inspect_event_combat_choice(session, choice_idx)
		sit = str(ci.get("situation", "foreseen"))
		if choice_idx < _current_event_odds.size() and _current_event_odds[choice_idx] is Dictionary:
			odds_d = _current_event_odds[choice_idx] as Dictionary
	elif enemy_override != "":
		odds_d = _prep_action_last_odds.duplicate(true)
	var prep_ctx: Dictionary = _build_fight_prep_context(
		choice_idx, sit, odds_d, enemy_override, enc_kind, is_pure_arena
	)
	_fight.open_fight_prep(prep_ctx)
	_sync_fight_prep_pending_edits()


func _on_retreat_wake_pref_toggled(pref_key: String, enabled: bool) -> void:
	if session == null or pref_key == "":
		return
	if _busy():
		_pending_retreat_wake_prefs[pref_key] = enabled
		return
	_job_kind = "retreat_wake_prefs"
	_job.start(session.run.bind(session.set_retreat_wake_prefs.bind({pref_key: enabled})))


func _on_retreat_wake_prefs_done(_result: Dictionary) -> void:
	if _pending_retreat_wake_prefs.is_empty():
		_refresh()


## Formats a localized season-cost label without raw Unicode emojis (pair with `UiSymbols.tex("sym_time")`).
func format_season_cost_text(seasons: int) -> String:
	if seasons <= 0:
		return _tf("ui.turn.season_cost_instant", "Instant")
	if seasons == 1:
		return _tf("ui.turn.season_cost_one", "1 season")
	return _tf("ui.turn.season_cost_many", "{n} seasons", {"n": seasons})


## True when [param pf] has no errors/quests/auctions/upkeep conflicts and its ONLY warning is
## `partial_season_lost` with `< 25%` of the current season spent (Council D4c: passive chip/toast, no modal block).
static func is_minor_partial_season_only(pf: Dictionary) -> bool:
	if bool(pf.get("has_errors", false)):
		return false
	if not Array(pf.get("threatened_quests", [])).is_empty():
		return false
	if not Array(pf.get("watched_auctions", [])).is_empty():
		return false
	if bool(pf.get("upkeep_shortfall", false)):
		return false
	var warnings_arr: Array = Array(pf.get("warnings", []))
	if warnings_arr.size() != 1 or not (warnings_arr[0] is Dictionary):
		return false
	var w0: Dictionary = warnings_arr[0] as Dictionary
	if str(w0.get("code", "")).strip_edges().to_lower() != "partial_season_lost":
		return false
	var wparams: Dictionary = Dictionary(w0.get("params", {}))
	var used_pct: int = int(w0.get("time_used_pct", wparams.get("time_used_pct", 100)))
	return used_pct < 25


## Runs read-only [method GameQuery.modal_action_preflight] for [param action_id] and returns the preflight result
## enriched with `season_cost_text`, `has_conflicts`, and `minor_partial_only`.
func preflight_time_action(action_id: String, opts: Dictionary = {}) -> Dictionary:
	var pf: Dictionary = GameQuery.modal_action_preflight(session, action_id, opts)
	var seasons_n: int = int(pf.get("seasons", 0))
	var warnings_arr: Array = Array(pf.get("warnings", []))
	var has_conflicts: bool = (
		not warnings_arr.is_empty()
		or (
			seasons_n > 0
			and (
				not Array(pf.get("threatened_quests", [])).is_empty()
				or not Array(pf.get("watched_auctions", [])).is_empty()
				or bool(pf.get("upkeep_shortfall", false))
			)
		)
	)
	var minor_only: bool = is_minor_partial_season_only(pf)
	pf["season_cost_text"] = format_season_cost_text(seasons_n)
	pf["has_conflicts"] = has_conflicts
	pf["minor_partial_only"] = minor_only
	pf["suppress_modal"] = minor_only
	return pf


func _localize_preflight_warning(wd: Dictionary, seasons_n: int) -> String:
	var code: String = str(wd.get("code", "")).strip_edges().to_lower()
	match code:
		"partial_season_lost":
			var wp: Dictionary = Dictionary(wd.get("params", {}))
			var pct: int = int(wd.get("time_used_pct", wp.get("time_used_pct", 0)))
			return _tf(
				"ui.preflight.warn_partial_season_lost",
				"{pct}% of the current season is already spent and will be forfeited.",
				{"pct": pct}
			)
		"travel_unreachable":
			return _tf("ui.preflight.warn_travel_unreachable", "Destination is currently unreachable.")
		"unsafe_seclusion_location":
			return _tf("ui.preflight.warn_unsafe_seclusion_location", "Closed-door seclusion requires a safe location.")
		"insufficient_focus_time":
			return _tf("ui.preflight.warn_insufficient_focus_time", "Less than half the season remains for seclusion.")
		"at_bottleneck":
			return _tf(
				"ui.preflight.warn_at_bottleneck",
				"Already at a realm bottleneck; cultivation progress will not advance until breakthrough."
			)
		"quest_deadline_threatened":
			return _tf(
				"ui.preflight.warn_quest_deadline_summary",
				"{count} active quest deadline(s) threatened by this {seasons}-season action.",
				{"count": int(wd.get("count", 1)), "seasons": seasons_n}
			)
		"watched_auction_conflict":
			return _tf(
				"ui.preflight.warn_watched_auction_summary",
				"{count} watched auction(s) occur during or before arrival after this {seasons}-season action.",
				{"count": int(wd.get("count", 1)), "seasons": seasons_n}
			)
		"upkeep_shortfall":
			return _tf(
				"ui.preflight.upkeep_shortfall",
				"Projected upkeep ({upkeep} LT) exceeds your Spirit Stones by {shortfall} LT",
				{
					"upkeep": HudReadouts.stones_text(float(int(wd.get("projected_upkeep_lt", 0))), _loc()),
					"shortfall": HudReadouts.stones_text(float(int(wd.get("shortfall_lt", 0))), _loc()),
				}
			)
		_:
			if code != "":
				var dyn_k: String = "ui.preflight.warn_" + code
				if _loc() != null and _loc().has_key(dyn_k):
					return _t(dyn_k)
			return _tf("ui.preflight.warn_generic", "This action has an active warning or prerequisite conflict.")


## Returns the currently visible inline preflight conflict warning panel, or null when closed.
func active_preflight_warning() -> PanelContainer:
	if _preflight_guard_panel != null and is_instance_valid(_preflight_guard_panel) and _preflight_guard_panel.visible:
		return _preflight_guard_panel
	return null


## Dismisses any active inline preflight conflict warning panel without committing the guarded action.
## When [param cancelled] is true (default, e.g. Cancel button or Escape), invokes any registered cancel callback
## and clears transient fight preparation if present.
func dismiss_preflight_warning(cancelled: bool = true) -> void:
	var had_panel: bool = _preflight_guard_panel != null and is_instance_valid(_preflight_guard_panel)
	var cancel_cb: Callable = _preflight_on_cancel
	_preflight_on_cancel = Callable()
	if had_panel:
		var p: Node = _preflight_guard_panel.get_parent()
		if p != null:
			p.remove_child(_preflight_guard_panel)
		_preflight_guard_panel.queue_free()
	_preflight_guard_panel = null
	if _z7_modal_holder != null and is_instance_valid(_z7_modal_holder) and _z7_modal_holder.get_child_count() == 0:
		_z7_modal_holder.visible = false
		_dim.visible = _centre.visible or _comparison.visible or (_perk_picker != null and _perk_picker.visible) or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
	if cancelled and had_panel:
		if cancel_cb.is_valid():
			cancel_cb.call()
		if session != null and _has_transient_fight_prep():
			_clear_fight_prep_async()


## Displays an inline Rosewood & Brass pre-advance conflict warning for [param preflight]
## (threatened quests, watched auctions, upkeep shortfall) with a `UiSymbols` clock season-cost badge
## and Cancel / Proceed Anyway buttons. Returns the built [PanelContainer].
func show_preflight_warning(
	preflight: Dictionary, on_confirm: Callable = Callable(), on_cancel: Callable = Callable()
) -> PanelContainer:
	dismiss_preflight_warning(false)
	_preflight_on_cancel = on_cancel
	var panel := PanelContainer.new()
	panel.name = "ModalPreflightWarningPanel"
	panel.theme_type_variation = &"WindowPanel"
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var root := _W.vbox(panel, 8, "PreflightRoot", true)
	var hdr_bar := _W.panel(
		root, _W.sb(Color("#24150E"), Illustrated.BRASS, 1, 3, 10.0, 6.0), "PreflightHeaderBar"
	)
	var hdr_row := _W.hbox(hdr_bar, 8, "PreflightHeaderRow", true)
	var warn_tex: Texture2D = UiSymbols.tex("status_warn")
	if warn_tex != null:
		var wic := _W.tex_rect(hdr_row, warn_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PreflightWarnIcon")
		wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_lbl := _W.wlbl(
		hdr_row,
		_tf("ui.preflight.title", "Time-Advancing Action Warning"),
		16,
		Illustrated.BONE,
		&"HeadingLabel",
		"PreflightTitle",
		true
	)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var seasons_n: int = int(preflight.get("seasons", 0))
	var cost_txt: String = str(preflight.get("season_cost_text", format_season_cost_text(seasons_n)))
	_W.icon_pill(
		hdr_row,
		"sym_time",
		cost_txt,
		Color("#E4CE9C"),
		Illustrated.BRASS,
		Illustrated.GILT,
		12,
		15,
		"PreflightTimeCostBadge"
	)
	var body_box := _W.panel(
		root, Illustrated.box(Color("#F2E4C4"), Color("#C98A28"), 1, 8.0, 3), "PreflightConflictsBox"
	)
	var body_col := _W.vbox(body_box, 4, "PreflightConflictsCol", true)
	var rendered_codes: Dictionary = {}
	for raw_q in Array(preflight.get("threatened_quests", [])):
		if raw_q is Dictionary:
			var qd: Dictionary = raw_q as Dictionary
			var qtxt: String = _tf(
				"ui.preflight.threatened_quest",
				"Quest deadline threatened: {name} ({seasons}s left)",
				{"name": str(qd.get("name", qd.get("id", ""))), "seasons": int(qd.get("seasons_left", 0))}
			)
			_W.wlbl(body_col, "• " + qtxt, 13, Illustrated.CINNABAR, &"", "PreflightQuestLine", true)
			rendered_codes["quest_deadline_threatened"] = true
	for raw_a in Array(preflight.get("watched_auctions", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var atxt: String = (
				_tf(
					"ui.preflight.watched_auction_open",
					"Watched auction open now at {venue}",
					{"venue": str(ad.get("venue", ""))}
				)
				if str(ad.get("status", "")) == "open"
				else _tf(
					"ui.preflight.watched_auction_soon",
					"Watched auction at {venue} opens in {seasons}s",
					{"venue": str(ad.get("venue", "")), "seasons": int(ad.get("seasons_until_open", 0))}
				)
			)
			_W.wlbl(body_col, "• " + atxt, 13, Color("#6E4600"), &"", "PreflightAuctionLine", true)
			rendered_codes["watched_auction_conflict"] = true
	if bool(preflight.get("upkeep_shortfall", false)):
		var utxt: String = _tf(
			"ui.preflight.upkeep_shortfall",
			"Projected upkeep ({upkeep} LT) exceeds your Spirit Stones by {shortfall} LT",
			{
				"upkeep": HudReadouts.stones_text(float(int(preflight.get("projected_upkeep_lt", 0))), _loc()),
				"shortfall": HudReadouts.stones_text(float(int(preflight.get("shortfall_lt", 0))), _loc()),
			}
		)
		_W.wlbl(body_col, "• " + utxt, 13, Illustrated.CINNABAR, &"", "PreflightUpkeepLine", true)
		rendered_codes["upkeep_shortfall"] = true
	var has_blocking_error: bool = false
	var seen_warn_keys: Dictionary = {}
	for raw_w in Array(preflight.get("warnings", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var sev: String = str(wd.get("severity", "warn")).strip_edges().to_lower()
		if sev == "error":
			has_blocking_error = true
		var wcode: String = str(wd.get("code", "")).strip_edges().to_lower()
		if wcode != "" and rendered_codes.has(wcode):
			continue
		var wtxt: String = _localize_preflight_warning(wd, seasons_n)
		var dedup_k: String = wcode if wcode != "" else wtxt
		if seen_warn_keys.has(dedup_k):
			continue
		seen_warn_keys[dedup_k] = true
		var wcol: Color = Illustrated.CINNABAR if sev == "error" else Color("#6E4600")
		var wname: String = ("PreflightErrorLine_" + wcode) if (sev == "error" and wcode != "") else (("PreflightWarnLine_" + wcode) if wcode != "" else "PreflightWarnLine")
		_W.wlbl(body_col, "• " + wtxt, 13, wcol, &"", wname, true)
	var btn_row := _W.hbox(root, 8, "PreflightButtons")
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	var cancel_btn := _W.btn(
		btn_row,
		_t("ui.dao_do.cancel"),
		func(): dismiss_preflight_warning(true),
		"PreflightCancelBtn",
		&"",
		Vector2(104, 34)
	)
	var proceed_btn := _W.btn(
		btn_row,
		_tf("ui.preflight.proceed_anyway", "Proceed Anyway"),
		func():
			if has_blocking_error:
				return
			dismiss_preflight_warning(false)
			if on_confirm.is_valid():
				on_confirm.call(),
		"PreflightProceedBtn",
		&"CommitButton",
		Vector2(148, 34),
		(
			{
				"title": _tf("ui.preflight.blocked_title", "Action Blocked"),
				"summary": _tf("ui.preflight.blocked_by_error_tip", "Resolve blocking requirement errors before proceeding."),
			}
			if has_blocking_error
			else null
		),
		has_blocking_error
	)
	var _unused_c: Button = cancel_btn
	var _unused_p: Button = proceed_btn
	if _z7_modal_holder != null and is_instance_valid(_z7_modal_holder):
		_z7_modal_holder.add_child(panel)
		_z7_modal_holder.visible = true
		_dim.visible = true
	else:
		add_child(panel)
	_preflight_guard_panel = panel
	return panel


func _maybe_confirm_time_action_preflight(
	action_id: String, opts: Dictionary, on_confirm: Callable, on_cancel: Callable = Callable()
) -> bool:
	if _preflight_bypass_once or session == null:
		return false
	var pf: Dictionary = preflight_time_action(action_id, opts)
	if not bool(pf.get("has_conflicts", false)):
		return false
	if bool(pf.get("minor_partial_only", false)):
		var warnings_arr: Array = Array(pf.get("warnings", []))
		if not warnings_arr.is_empty() and warnings_arr[0] is Dictionary and _toast_stack != null:
			var msg_minor: String = _localize_preflight_warning(warnings_arr[0] as Dictionary, int(pf.get("seasons", 1)))
			_toast_stack.push_toast({"text": msg_minor, "kind": "info", "icon": "sym_time"})
		return false
	show_preflight_warning(
		pf,
		func():
			_preflight_bypass_once = true
			if on_confirm.is_valid():
				on_confirm.call()
			_preflight_bypass_once = false,
		on_cancel
	)
	return true


func _on_option_chosen(index: int) -> void:
	if _job.is_running():
		return
	var ci: Dictionary = GameQuery.inspect_event_combat_choice(session, index)
	if bool(ci.get("is_combat", false)) and not bool(ci.get("skip_prep", false)) and _fight != null:
		var odds_d: Dictionary = (
			_current_event_odds[index]
			if (index >= 0 and index < _current_event_odds.size() and _current_event_odds[index] is Dictionary)
			else {}
		)
		var prep_ctx: Dictionary = GameQuery.fight_prep_context(
			session, index, str(ci.get("situation", "foreseen")), odds_d
		)
		# FP-19: auto-bypass FightPrepOverlay when the player has 0 prep options AND odds were already shown on the event card.
		var odds_already_shown: bool = (
			not odds_d.is_empty() and not Dictionary(odds_d.get("fight_odds", {})).is_empty()
		)
		if not has_any_prep_options(prep_ctx) and odds_already_shown:
			_dispatch_event_choice(index)
			return
		_centre.clear_external_bars()
		_centre.hide_window()
		_pending_prep_choice_index = index
		_tips.close_all()
		_fight.open_fight_prep(prep_ctx)
		_screen_open_id += 1
		_refresh_onboarding_hint()
		return
	_dispatch_event_choice(index)


func _on_fight_prep_confirmed() -> void:
	_cancel_prep_odds_debounce()
	var has_queued_edits: bool = not _prep_toggle_queue.is_empty()
	if _pending_prep_choice_index >= 0:
		var idx: int = _pending_prep_choice_index
		_pending_prep_choice_index = -1
		if _fight != null:
			_fight.close_fight_prep()
			_fight.visible = false
		if _job.is_running() or has_queued_edits:
			_pending_confirmed_prep_choice = idx
			if not _job.is_running() and not _prep_toggle_queue.is_empty():
				var next_c: Dictionary = _prep_toggle_queue.pop_front()
				_on_fight_prep_changed(str(next_c.get("action", "")), next_c.get("params", null))
			return
		_pending_confirmed_prep_choice = -1
		_dispatch_event_choice(idx)
		return
	if not _pending_prep_action.is_empty():
		var act: Dictionary = _pending_prep_action.duplicate(true)
		_pending_prep_action.clear()
		if _fight != null:
			_fight.close_fight_prep()
			_fight.visible = false
		if _job.is_running() or has_queued_edits:
			_pending_confirmed_prep_action = act
			if not _job.is_running() and not _prep_toggle_queue.is_empty():
				var next_a: Dictionary = _prep_toggle_queue.pop_front()
				_on_fight_prep_changed(str(next_a.get("action", "")), next_a.get("params", null))
			return
		_pending_confirmed_prep_action.clear()
		_dispatch_pending_prep_action(act)


func _dispatch_pending_prep_action(act: Dictionary) -> void:
	if act.is_empty() or _busy():
		return
	match str(act.get("kind", "")):
		"quest_start_stage":
			var was_bypass: bool = _preflight_bypass_once
			if bool(act.get("preflight_checked", false)):
				_preflight_bypass_once = true
			_on_window_action("__prep_confirmed__", "quest_start_stage", Array(act.get("args", [])).duplicate(true))
			_preflight_bypass_once = was_bypass
		"enter_evergreen_tournament", "challenge_for_sect_head", "claim_sect_head_succession":
			var k_act: String = str(act.get("dispatch_action", act.get("kind", "")))
			_on_window_action("__prep_confirmed__", k_act, Array(act.get("args", [])).duplicate(true))
		"verb":
			var vparams: Dictionary = Dictionary(act.get("params", {})).duplicate(true)
			vparams["_prep_confirmed"] = true
			_dispatch_verb(str(act.get("person_id", "")), str(act.get("verb_id", "")), vparams)


static func _situation_name_from_raw(raw_sit: Variant) -> String:
	if raw_sit is int or raw_sit is float:
		match int(raw_sit):
			FightRequest.Situation.AMBUSH:
				return "ambush"
			FightRequest.Situation.BLIND:
				return "blind"
			_:
				return "foreseen"
	var s: String = str(raw_sit).strip_edges().to_lower()
	return s if s != "" else "foreseen"


func _inspect_quest_defeat_stage(quest_id: String) -> Dictionary:
	if session == null or quest_id == "":
		return {}
	var journal: Dictionary = GameQuery.quests_journal(session)
	for raw_q in Array(journal.get("active", [])):
		if not (raw_q is Dictionary):
			continue
		var qd: Dictionary = raw_q as Dictionary
		if str(qd.get("id", "")) != quest_id:
			continue
		var cur_st: Dictionary = Dictionary(qd.get("current_stage", {}))
		if str(cur_st.get("kind", "")) != "defeat":
			return {}
		var cur_pl: String = str(cur_st.get("place_id", ""))
		if cur_pl != "" and cur_pl != _here_id():
			return {}
		var sit: String = _situation_name_from_raw(cur_st.get("situation", "foreseen"))
		return {
			"is_defeat": true,
			"situation": sit,
			"enemy_id": str(cur_st.get("target_id", "")),
			"skip_prep": sit == "blind",
		}
	return {}


func _dispatch_event_choice(index: int) -> void:
	if _job.is_running():
		return
	_last_chosen_event = _current_event_view.duplicate(true)
	_last_chosen_index = index
	_event_preview_override = {}
	_event_preview_event_key = ""
	_centre.clear_external_bars()
	_centre.hide_window()
	_job_kind = "choose"
	_job.start(session.run.bind(session.choose.bind(index)))


func _live_fight_subtitle(fv: Dictionary) -> String:
	var sit: String = str(fv.get("situation", "foreseen")).strip_edges().to_lower()
	match sit:
		"ambush":
			return _t("ui.fight.live_ambush")
		"blind":
			return _t("ui.fight.live_blind")
	return _t("ui.fight.live_foreseen")


func _on_choice_done(result: Dictionary) -> void:
	turn.window_open = false
	_event_preview_override = {}
	_event_preview_event_key = ""
	_rebuild_places()
	_refresh()
	_audio.on_action_result("choose", result)
	_maybe_trigger_breakthrough_stinger("choose", result)
	_maybe_trigger_milestone_payoffs("choose", result)
	_sync_music_context()
	consume_newly_earned_achievements(result)
	if (
		result.has("fight_view")
		and result.fight_view is Dictionary
		and bool((result.fight_view as Dictionary).get("ok", false))
		and _fight != null
	):
		_pending_post_fight_choice = result.duplicate(true)
		_tips.close_all()
		_win.close_panel()
		_open_fight_screen(result.fight_view as Dictionary, _live_fight_subtitle(result.fight_view as Dictionary), true)
		_update_hint_banner_visibility()
		return
	_finish_choice_after_fight(result)


func _finish_choice_after_fight(result: Dictionary) -> void:
	if (
		bool(result.get("ascension_routed", false))
		and not bool(result.get("ritual_bypassed", false))
		and result.get("tribulation") is Dictionary
		and not Array((result["tribulation"] as Dictionary).get("waves", [])).is_empty()
	):
		_open_full("tribulation", "result")
		_sync_music_context()
		return
	if _needs_succession():
		_open_full("succession")
		return
	var lines: Array = Array(result.get("lines", [])).duplicate()
	var outcome_meta: Dictionary = _build_outcome_locale_meta()
	if session.has_pending_mercy():
		var mview: Dictionary = GameQuery.pending_event(session)
		var loc_lines: Array = (
			CentreWindow.localize_outcome_summary_lines(lines, outcome_meta, _loc())
			if not outcome_meta.is_empty()
			else lines
		)
		var check_line: String = ""
		var eff_lines: Array = []
		var body_parts := PackedStringArray()
		for raw_l in loc_lines:
			var s: String = str(raw_l)
			if s.begins_with("> "):
				check_line = s.substr(2)
			elif s.begins_with("  "):
				eff_lines.append(s.strip_edges())
			elif s.strip_edges() != "":
				body_parts.append(s)
		turn.window_open = true
		var mercy_title: String = str(mview.get("title", _t("ui.map.inh_oat_sinh_tu")))
		if not outcome_meta.is_empty():
			var loc_ev: Dictionary = CentreWindow.resolve_localized_event_view(_last_chosen_event, _loc())
			if str(loc_ev.get("title", "")) != "":
				mercy_title = str(loc_ev["title"])
		_centre.show_mercy_result(
			mercy_title,
			check_line,
			eff_lines,
			"\n".join(body_parts) if not body_parts.is_empty() else str(mview.get("text", "")),
			mview
		)
		_refresh_turn_button()
		return
	lines = _append_season_achievement_echo(lines)
	if str(session.pending_blocker().get("kind", "none")) == "way_glimpse" and _open_way_glimpse_if_pending(false):
		return
	var summary_title: String = _t("ui.map.outcome")
	var use_default_outcome_title: bool = true
	if _is_ended_playthrough() and _is_ascended_playthrough():
		summary_title = _t("ui.succession.ascended_title")
		use_default_outcome_title = false
		_prefer_music_track(TRIB_CALM_TRACK_ID)
		_sync_music_context()
	if not outcome_meta.is_empty() and use_default_outcome_title:
		outcome_meta["use_outcome_title"] = true
	_centre_summary(summary_title, lines, outcome_meta)


func _build_outcome_locale_meta() -> Dictionary:
	var meta: Dictionary = GameQuery.last_event_resolve_meta(session)
	if meta.is_empty() and not _last_chosen_event.is_empty():
		var chs: Array = Array(_last_chosen_event.get("choices", []))
		var ch_d: Dictionary = (
			chs[_last_chosen_index] as Dictionary
			if (_last_chosen_index >= 0 and _last_chosen_index < chs.size() and chs[_last_chosen_index] is Dictionary)
			else {}
		)
		meta = {
			"template_id": str(_last_chosen_event.get("template_id", "")),
			"source_domain": str(_last_chosen_event.get("source_domain", "")),
			"choice_index": _last_chosen_index,
			"orig_choice_index": int(ch_d.get("orig_idx", _last_chosen_index)),
			"choice_label": str(ch_d.get("label", "")),
			"subs": Dictionary(_last_chosen_event.get("subs", {})).duplicate(true),
		}
	return meta


func _on_mercy_chosen(kill: bool) -> void:
	if _job.is_running():
		return
	_centre.hide_window()
	_mercy_kill_choice = kill
	_job_kind = "mercy"
	_job.start(session.run.bind(session.choose_mercy.bind(kill)))


func _on_mercy_done(result: Dictionary) -> void:
	turn.window_open = false
	_event_preview_override = {}
	_event_preview_event_key = ""
	# FP-21a: Định Đoạt Sinh Tử resolves audibly, with contrasting cues: a low, heavy strike for execute and a warm
	# guzheng phrase for spare.
	if _audio != null and bool(result.get("ok", true)):
		if _mercy_kill_choice:
			_audio.play_sfx("sfx_mercy_execute", 1.0, -3.0)
		else:
			_audio.play_sfx("sfx_mercy_spare", 1.0, -3.0)
	_rebuild_places()
	_refresh()
	_win.refresh()
	consume_newly_earned_achievements(result)
	if _needs_succession():
		_open_full("succession")
		return
	_centre_summary(_t("ui.map.outcome"), _append_season_achievement_echo(Array(result.get("lines", []))))


func _open_sheet() -> void:
	_open_sheet_from(_sheet_button)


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
	var test_run: bool = _is_test_run()
	_settings = PlayerSettings.new(_wcfg.get("settings", {}), "" if test_run else "user://settings.cfg")
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(_args)
	var cli_locale: String = _arg_value("--locale", "")
	var enabled_opts: Array = Array(
		loc.enabled_locales(all_args.has("--dev-locales") or cli_locale == Loc.PSEUDO_LOCALE)
	)
	_settings.set_options("locale", enabled_opts)
	_settings.change_validator = func(k: String, _v: Variant) -> Dictionary:
		return {"ok": false, "reason": _t("err.busy.season_resolving")} if (k == "locale" and _job_busy()) else {"ok": true}
	_settings.change_rejected.connect(_on_setting_change_rejected)
	_settings.changed.connect(_on_player_setting_changed)
	var boot_locale: String = (
		cli_locale
		if (cli_locale != "" and (enabled_opts.has(cli_locale) or cli_locale == Loc.PSEUDO_LOCALE))
		else (
			str(_settings.value("locale"))
			if _settings.is_stored("locale")
			else PlayerSettings.detect_boot_locale(enabled_opts)
		)
	)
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
	_audio.configure(
		(
			gd.file("audio_config")
			if (gd != null and gd.registry != null and gd.registry.has_file("audio_config"))
			else {}
		),
		_settings
	)
	# FP-49: configure CombatSfxMixer at MapScreen startup so TribulationScreen never runs on an unconfigured mixer.
	if gd != null and gd.registry != null and gd.registry.has_file("sfx_recipes"):
		_audio.configure_combat_sfx(gd.file("sfx_recipes"))
	if not _audio.music_track_started.is_connected(_on_music_track_started):
		_audio.music_track_started.connect(_on_music_track_started)
	_audio.bind_ui_tree(self)
	_music_player.configure(_audio, _settings, loc)
	for lc in [_full, _win, _hint_banner, _alert_row, _toast_stack, _music_player]:
		lc.refresh_locale()
	_apply_settings.call_deferred()
	_W.clear(_z2_box, [_sheet_button])
	_z2_dividers.clear()
	_z2_outliner_btn = null
	_z2_outliner_badge = null
	_win_btn_meta.clear()
	for w in Array(_wcfg.get("window_buttons", {}).get("list", [])):
		var kind: String = str(w.get("kind", ""))
		var label: String = _t_dyn(str(w.get("label", kind)))
		var key_str: String = str(w.get("key", ""))
		var built: bool = bool(w.get("built", false))
		if kind == "character":
			_win_icon(_sheet_button, str(w.get("icon", "")))
			_win_btn_meta[kind] = {
				"label": label, "key": key_str, "built": true, "badge": _attach_hotkey_badge(_sheet_button, key_str)
			}
			continue
		var b := Button.new()
		b.text = label + ((" (%s)" % key_str) if built and key_str != "" else "")
		if kind == "places":
			b.pressed.connect(func(): _toggle_places(b))
			_places_button = b
		elif built:
			WindowUiHelpers.set_ui_audio_silent(b)
			b.pressed.connect(func(): _toggle_window(kind, b))
		else:
			b.disabled = true
			var w_reason: String = str(w.get("reason", ""))
			TooltipLayer.set_tip(b, _t_dyn(w_reason) if w_reason != "" else _t("ui.map.not_in_game_screens"))
			b.visible = _args.has("--show-unbuilt")
		_win_icon(b, str(w.get("icon", "")))
		_win_btn_meta[kind] = {
			"label": label, "key": key_str, "built": built, "badge": _attach_hotkey_badge(b, key_str if built else "")
		}
		_win_buttons[kind] = b
		_z2_box.add_child(b)
	if not _win_buttons.has("economy"):
		var econ_lbl: String = _t("ui.map.economy")
		var econ_btn := Button.new()
		econ_btn.name = "EconomyButton"
		econ_btn.text = econ_lbl + " (E)"
		WindowUiHelpers.set_ui_audio_silent(econ_btn)
		econ_btn.pressed.connect(func(): _toggle_window("economy", econ_btn))
		_win_icon(econ_btn, "res://assets/icons/trade_goods/class_ore1.png")
		_win_btn_meta["economy"] = {
			"label": econ_lbl, "key": "E", "built": true, "badge": _attach_hotkey_badge(econ_btn, "E")
		}
		_win_buttons["economy"] = econ_btn
		_z2_box.add_child(econ_btn)
	_attach_news_unread_badge()
	# Group the 13 Z2 rail buttons into 3 brass-separated clusters (Self / World / Chronicles) on desktop.
	var z2_clusters: Array = [
		["character", "inventory", "dao_do", "abode"],
		["places", "provinces", "economy", "sect", "relationships"],
		["quests", "news", "rankings", "codex"],
	]
	var child_idx: int = 0
	for ci in z2_clusters.size():
		if ci > 0:
			var sep_wrap := MarginContainer.new()
			sep_wrap.name = "Z2ClusterDivider_%d" % (ci - 1)
			sep_wrap.add_theme_constant_override("margin_top", 2)
			sep_wrap.add_theme_constant_override("margin_bottom", 2)
			sep_wrap.add_theme_constant_override("margin_left", 6)
			sep_wrap.add_theme_constant_override("margin_right", 6)
			sep_wrap.custom_minimum_size = Vector2(0.0, 6.0)
			sep_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sep_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hairline := ColorRect.new()
			hairline.color = Color(Illustrated.BRASS, 0.45)
			hairline.custom_minimum_size = Vector2(0.0, 2.0)
			hairline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sep_wrap.add_child(hairline)
			_z2_box.add_child(sep_wrap)
			_z2_box.move_child(sep_wrap, child_idx)
			_z2_dividers.append(sep_wrap)
			child_idx += 1
		for wk in Array(z2_clusters[ci]):
			var wb: Button = _win_buttons.get(str(wk), null) as Button
			if wb != null and wb.get_parent() == _z2_box:
				_z2_box.move_child(wb, child_idx)
				child_idx += 1
	# Compact 7x2 slot #14: Outliner toggle button (eliminates orphan row & "Outlin..." truncation at 720p).
	_z2_outliner_btn = Button.new()
	_z2_outliner_btn.name = "CompactOutlinerToggleBtn"
	_z2_outliner_btn.toggle_mode = true
	_z2_outliner_btn.visible = false
	var out_pin_path: String = "res://assets/ui/ornaments/tooltip_pin_brass.png"
	var out_ic: Texture2D = (
		load(out_pin_path) as Texture2D if ResourceLoader.exists(out_pin_path) else UiSymbols.tex("status_star")
	)
	if out_ic != null:
		_z2_outliner_btn.icon = out_ic
		_z2_outliner_btn.expand_icon = false
		_z2_outliner_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_z2_outliner_badge = _attach_hotkey_badge(_z2_outliner_btn, "O")
	_z2_outliner_btn.pressed.connect(
		func():
			var next_open: bool = not _outliner.is_open()
			_outliner.set_open(next_open)
			if _settings != null:
				_settings.set_value("outliner_open", next_open)
			_layout_right_rail.call_deferred()
	)
	_z2_box.add_child(_z2_outliner_btn)
	if _outliner_plate == null:
		_outliner_plate = _W.panel(null, _W.sb(Color("#22140D", 0.94), Color("#A88444"), 1, 4, 8.0, 6.0))
		_outliner_plate.theme_type_variation = &"WoodPanel"
		_outliner_plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		var osc := _W.scroll(_outliner_plate)
		_outliner_stack = VBoxContainer.new()
		_outliner_stack.name = "OutlinerStack"
		_outliner_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_outliner_stack.add_theme_constant_override(&"separation", 6)
		osc.add_child(_outliner_stack)
		_first_steps_card = _build_first_steps_card()
		_outliner_stack.add_child(_first_steps_card)
		_outliner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_outliner_stack.add_child(_outliner)
		add_child(_outliner_plate)
		move_child(_outliner_plate, _z2_box.get_index() + 1)
		_zones.append(_outliner_plate)
	_pins = OutlinerPins.new("" if test_run else "user://outliner_pins.cfg", int(_wcfg.get("outliner_pins_max", 12)))
	_dao_do_screen.cfg = _wcfg.get("dao_do", {})
	_dao_do_screen.tree = DaoDoTree.load_map(gd)
	_dao_do_screen.way_effect_rules = _way_effect_rules_map()
	if session != null:
		_dao_do_screen.way_effect_not_run = GameQuery.way_effect_not_run_map(session)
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
		if (
			bool(w.get("built", false))
			and str(w.get("key", "")) != ""
			and OS.find_keycode_from_string(str(w.key)) == key
		):
			return str(w.kind)
	for pair in [
		[&"ui_open_refining", KEY_F, "refining"],
		[&"ui_open_beasts", KEY_B, "beasts"],
		[&"ui_open_economy", KEY_E, "economy"],
		[&"ui_open_market", KEY_M, "market"],
		[&"ui_open_talismans", KEY_T, "talismans"]
	]:
		if InputMap.has_action(pair[0]):
			for ev in InputMap.action_get_events(pair[0]):
				if (
					ev is InputEventKey
					and ((ev as InputEventKey).physical_keycode == key or (ev as InputEventKey).keycode == key)
				):
					return pair[2]
		elif key == pair[1]:
			return pair[2]
	return ""


## Opens window [param kind] (scrolled to [param section]) in the host; [param opener] gets focus back on close.
## Returns true when [member _win] opened [param kind], false when blocked by a busy job, opener guard, or reader failure.
func _open_window(kind: String, subject: String = "", section: String = "", opener: Control = null) -> bool:
	var sessionless_ok: bool = session == null and kind in ["codex", "wiki"]
	if (_job_busy() if sessionless_ok else _busy()) or (_full.visible and opener is ResourceBox):
		return false
	_close_context_menu()
	for qk in [
		"inventory", "relationships", "rankings", "codex", "quests", "news", "beasts", "market", "barter", "economy"
	]:
		var qnw: GameWindow = _win.window(qk)
		if qnw != null and "cfg" in qnw:
			qnw.set("cfg", _wcfg)
	var rk: RankingsWindow = _win.window("rankings") as RankingsWindow
	if rk != null and gd != null:
		rk.realm_names = gd.realms().map(func(r): return str(r.get("name", "")))
	_sync_compact_windows(false)
	var w: CharacterWindow = _win.window("character") as CharacterWindow
	if w != null:
		w.gd = gd
		w.lifespan_warn_share = float(_cfg.get("lifespan_warn_share", 0.1))
	_screen_open_id += 1
	if kind != "wiki" and _wiki_suspended_full:
		_close_full()
	if kind == "market":
		_mark_first_step_done("market")
	if not _win.open(kind, subject, section, opener):
		return false
	_update_hint_banner_visibility()
	_refresh_onboarding_hint()
	_sync_music_context()
	return true


## Syncs compact mode (< compact_width, e.g. 1280x720) to all Z6 windows (including ProvinceWindow) and PlacesPanel;
## when [param refresh_open] is true (viewport resize), rebuilds any currently open window whose compact flag flipped.
func _sync_compact_windows(refresh_open: bool = false) -> void:
	if not is_inside_tree():
		return
	var is_compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	var win_changed: bool = false
	for k in [
		"character",
		"inventory",
		"relationships",
		"rankings",
		"sect",
		"wiki",
		"codex",
		"quests",
		"news",
		"provinces",
		"places",
		"beasts",
		"market",
		"barter",
		"economy"
	]:
		var win_node: GameWindow = _win.window(k)
		if win_node != null and win_node.compact != is_compact:
			win_node.compact = is_compact
			if _win.visible and _win.current_kind() == k:
				win_changed = true
	var places_changed: bool = false
	if _places != null and "compact" in _places and bool(_places.get("compact")) != is_compact:
		_places.set("compact", is_compact)
		places_changed = _places.visible
	if _panel != null and "compact" in _panel and bool(_panel.get("compact")) != is_compact:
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
	_position_alert_row.call_deferred()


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


func _read_window(kind: String, subject: String) -> Dictionary:
	if _job_busy():
		return {}
	if _in_locale_refresh and kind != "wiki" and kind != "tribulation":
		return {}
	if session == null:
		if kind == "codex" and gd != null:
			var preview_s := GameSession.new(gd, null, null, _codex_store, _achievement_store)
			return GameQuery.codex_view(preview_s)
		if kind != "wiki":
			return {}
	var out: Dictionary = _WindowRouter.read_window(
		kind,
		subject,
		{
			"session": session,
			"gd": gd,
			"loc": _loc(),
			"stone_format": _stone_format(),
			"pins": _pins,
			"world_key": _world_key(),
			"map_center_province_id": _map.province_at(_map.size * 0.5) if kind == "provinces" and subject == "" else 0,
			"sect_beast_hall_cb": _sect_beast_hall_view,
			"tribulation_view_cb": _tribulation_view
		}
	)
	if kind == "market" and not out.is_empty() and session != null:
		out = MarketWindow.enrich_from_wave_b(out, {}, {}, GameQuery.economy_view(session))
		if not (out.get("shadow_desk", null) is Dictionary) or (out["shadow_desk"] as Dictionary).is_empty():
			out["shadow_desk"] = GameQuery.shadow_desk_view(session, subject)
	return out


## Opens the Lv 110 Ascension Ritual & Peaceful Retirement full screen (`TribulationScreen.MODE_ASCENSION`).
func open_ascension_ritual() -> void:
	if _busy() or session == null:
		return
	_open_full("tribulation", TribulationScreen.MODE_ASCENSION)


func _on_unknown_window(kind: String, subject: String, section: String) -> void:
	if kind == "ascension":
		_open_full("tribulation", TribulationScreen.MODE_ASCENSION, section)
	elif _full.has_kind(kind):
		_open_full(kind, subject, section)
	elif kind == "person":
		_open_person(subject, _end_turn)
	elif kind == "place":
		_open_place_details(subject)
	elif kind == "places":
		_win.close_panel()
		_toggle_places(_places_button)
	else:
		_toast_or_note(_t("ui.map.that_window_is_not_in_the_game_screens_yet"))


func _clear_news_cta_suppress() -> void:
	_suppress_next_news_cta_action = ""


func _on_news_strategic_cta(cta_kind: String, payload: Dictionary) -> void:
	if _busy():
		return
	match cta_kind:
		"open_war_lens":
			_suppress_next_news_cta_action = "open_war_lens"
			_clear_news_cta_suppress.call_deferred()
			var target: String = str(payload.get("place_id", payload.get("war_id", payload.get("sect_id", ""))))
			_on_window_action("news_cta", "open_war_lens", [target])
		"locate_wonder":
			_suppress_next_news_cta_action = "locate_wonder"
			_clear_news_cta_suppress.call_deferred()
			var w_pid: String = str(payload.get("place_id", ""))
			_on_window_action("news_cta", "locate_wonder", [w_pid])
		"enter_tournament":
			_suppress_next_news_cta_action = "enter_evergreen_tournament"
			_clear_news_cta_suppress.call_deferred()
			_on_window_action("news_cta", "enter_tournament", [])
		"open_market":
			var m_pid: String = str(payload.get("place_id", ""))
			_on_window_action("news_cta", "open_market", [m_pid])


func _on_window_action(_kind: String, action: String, args: Array) -> void:
	if _busy():
		return
	if _kind == "news" and _suppress_next_news_cta_action != "" and action == _suppress_next_news_cta_action:
		_suppress_next_news_cta_action = ""
		return
	match action:
		"person_verb":
			_on_verb(str(args[0]), str(args[1]), args[2] if args.size() > 2 and args[2] is Dictionary else {})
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
		"travel_place":
			_open_comparison(TurnController.FOCUS_TRAVEL, str(args[0]))
			return
		"open_ascension_ritual":
			open_ascension_ritual()
			return
		"benchmark_vs_reference":
			if session != null:
				var bm_samples: int = maxi(1, int(args[0])) if args.size() > 0 else 24
				var bm_tgt: String = "dao_do" if _kind == "dao_do" else "character"
				_start_benchmark_job(bm_samples, bm_tgt)
			return
		"watch_sample_spar":
			var sp_bucket: String = str(args[0]) if args.size() > 0 else "typical"
			var sp_opts: Dictionary = Dictionary(args[1]) if (args.size() > 1 and args[1] is Dictionary) else {}
			_open_sample_spar(sp_bucket, sp_opts)
			return
		"open_war_lens":
			_win.close_panel()
			_set_province_mode(MapView.MODE_DIPLO_WAR)
			if args.size() > 0 and str(args[0]) != "" and _map != null:
				_map.jump_to_place(str(args[0]))
			return
		"locate_wonder":
			_win.close_panel()
			var w_pid: String = str(args[0]) if args.size() > 0 else ""
			if w_pid != "" and _map != null:
				_map.jump_to_place(w_pid)
				_open_place_details(w_pid)
			return
		"enter_tournament":
			if session != null:
				var etv: Dictionary = GameQuery.evergreen_tournament_view(session)
				if not bool(etv.get("is_here", false)) and str(etv.get("place_id", "")) != "":
					_win.close_panel()
					_open_comparison(TurnController.FOCUS_TRAVEL, str(etv.get("place_id", "")))
					return
			_on_window_action(_kind, "enter_evergreen_tournament", [])
			return
		"open_market":
			_win.close_panel()
			var m_pid: String = str(args[0]) if (args.size() > 0 and str(args[0]) != "") else _here_id()
			if m_pid != "":
				_open_market(m_pid)
			return
	if _is_ended_playthrough():
		var ro_msg: String = _t("ui.map.this_life_has_ended_actions_are_disabled_in")
		_win.show_reply([ro_msg])
		_full.show_reply([ro_msg])
		if action in _FIGHT_PREP_ACTIONS and (_fight_prep_edits_in_flight or (_fight != null and _fight.is_fight_prep_open())):
			_finish_fight_prep_edit(action, {"ok": false, "lines": [ro_msg]}, false)
		return
	if action == "breakthrough" and _kind != "tribulation":
		if bool(GameQuery.tribulation_preview(session).get("active", false)):
			_pending_bt_args = args.duplicate()
			_open_full("tribulation", "confirm")
			return
		if bool(GameQuery.ascension_preview(session, _loc()).get("eligible", false)):
			_open_full("tribulation", TribulationScreen.MODE_ASCENSION)
			return
	if action == "quest_start_stage" and _kind != "__prep_confirmed__" and _fight != null and not args.is_empty():
		var q_info: Dictionary = _inspect_quest_defeat_stage(str(args[0]))
		if bool(q_info.get("is_defeat", false)) and not bool(q_info.get("skip_prep", false)):
			if not _preflight_bypass_once:
				if _maybe_confirm_time_action_preflight(
					action, {}, func(): _on_window_action(_kind, action, args.duplicate(true))
				):
					return
			var q_sit: String = str(q_info.get("situation", "foreseen"))
			var q_eid: String = str(q_info.get("enemy_id", ""))
			_prep_action_last_odds.clear()
			var q_prep_ctx: Dictionary = _build_fight_prep_context(-1, q_sit, {}, q_eid, "")
			_pending_prep_action = {
				"kind": "quest_start_stage",
				"enemy_id": q_eid,
				"situation": q_sit,
				"encounter_kind": "",
				"preflight_checked": true,
				"args": args.duplicate(true),
			}
			_tips.close_all()
			_win.close_panel()
			_fight.open_fight_prep(q_prep_ctx)
			_request_prep_action_odds_preview(q_eid, q_sit)
			_screen_open_id += 1
			_refresh_onboarding_hint()
			return
	if (
		action in ["enter_evergreen_tournament", "challenge_for_sect_head", "claim_sect_head_succession"]
		and _kind != "__prep_confirmed__"
		and _fight != null
		and session != null
	):
		var climax_rival_id: String = ""
		var climax_dispatch: String = action
		var climax_kind: String = ""
		if action == "enter_evergreen_tournament":
			var trn_v: Dictionary = GameQuery.evergreen_tournament_view(session)
			if bool(trn_v.get("can_enter", false)):
				climax_rival_id = str(trn_v.get("incumbent_id", "")).strip_edges()
				climax_kind = "tournament"
		else:
			var pl_id_c: String = str(GameQuery.player(session).get("id", ""))
			var pol_c: Dictionary = GameQuery.sect_politics_detail(session)
			var pend_c: Dictionary = Dictionary(pol_c.get("pending_head_succession", {}))
			var cand_id: String = str(pend_c.get("contender_id", "")).strip_edges()
			if cand_id != "" and cand_id != pl_id_c:
				climax_rival_id = cand_id
			else:
				var sv_c: Dictionary = GameQuery.sect(session)
				var s_head: Dictionary = Dictionary(Dictionary(sv_c.get("sect", {})).get("leader", {}))
				var head_id: String = str(s_head.get("id", Dictionary(sv_c.get("sect", {})).get("leader_id", ""))).strip_edges()
				if head_id != "" and head_id != pl_id_c:
					climax_rival_id = head_id
			if climax_rival_id != "":
				climax_dispatch = "challenge_for_sect_head"
				climax_kind = "sect_head_trial"
		if climax_rival_id != "":
			_prep_action_last_odds.clear()
			var c_prep_ctx: Dictionary = _build_fight_prep_context(-1, "foreseen", {}, climax_rival_id, climax_kind, true)
			_pending_prep_action = {
				"kind": action,
				"dispatch_action": climax_dispatch,
				"enemy_id": climax_rival_id,
				"situation": "foreseen",
				"encounter_kind": climax_kind,
				"pure_arena": true,
				"args": args.duplicate(true),
			}
			_tips.close_all()
			_win.close_panel()
			_fight.open_fight_prep(c_prep_ctx)
			_request_prep_action_odds_preview(climax_rival_id, "foreseen", true)
			_screen_open_id += 1
			_refresh_onboarding_hint()
			return
	if action in ["hatch_beast", "hatch_insect"] and _kind == "inventory":
		_win.close_panel()
	if action == "tree_apply":
		var plan_nodes: Array = Array(args[0]).duplicate() if (args.size() > 0 and args[0] is Array) else []
		var plan_masteries: Variant = args[1] if args.size() > 1 else []
		_on_window_action("dao_do", "allocate_dao_do_plan", [plan_nodes, plan_masteries])
		return
	if action == "appraise_barter":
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
		_job.start(func() -> Dictionary: return GameQuery.appraise_barter(session, ap_npc, ap_pids, ap_nids))
		return
	var is_seal_multi_begin: bool = action == "multi_begin" and args.size() > 0 and str(args[0]) == "seal_phu_bao"
	var preflight_verbs := [
		"search",
		"craft",
		"refine",
		"custom_forge",
		"named_forge",
		"tier_raise",
		"commission_tier_raise",
		"temper_affixes",
		"elevate_grade",
		"reattune_masterwork_art",
		"attune_natal",
		"draw_talisman",
		"closed_door",
		"retreat_until_ripe",
		"build_work",
		"raise_abode",
		"claim_abode",
		"open_abode",
		"formation_build",
		"abode_sleep",
		"quest_mission",
		"quest_start_stage",
		"seal_phu_bao",
		"hatch_beast",
		"hatch_insect",
		"advance_beast",
		"evolve_swarm",
		"teleport",
		"meditate_heart_demon",
	]
	if not _preflight_bypass_once and (is_seal_multi_begin or action in preflight_verbs):
		var pf_action_id: String = "seal_phu_bao" if is_seal_multi_begin else action
		var pf_opts: Dictionary = {}
		var pf_cancel_cb: Callable = Callable()
		var skip_batch_pf: bool = false
		if action == "closed_door" and not args.is_empty():
			pf_opts["years"] = int(args[0])
		elif is_seal_multi_begin and args.size() > 1 and args[1] is Dictionary:
			var sb_params: Dictionary = args[1] as Dictionary
			if sb_params.has("seasons"):
				pf_opts["seasons"] = int(sb_params.get("seasons", 1))
		elif action == "craft" and _abode_screen != null and is_instance_valid(_abode_screen):
			var b_max: int = int(_abode_screen.get("_brew_batch_max_attempts"))
			var b_att: int = int(_abode_screen.get("_brew_batch_attempts"))
			if b_max > 1:
				if _brew_batch_preflight_approved and b_att > 1:
					skip_batch_pf = true
				else:
					pf_opts["seasons"] = b_max
					pf_cancel_cb = func():
						_brew_batch_preflight_approved = false
						if _abode_screen != null and is_instance_valid(_abode_screen):
							_abode_screen.cancel_brew_batch()
		if not skip_batch_pf:
			if _maybe_confirm_time_action_preflight(
				pf_action_id,
				pf_opts,
				func():
					if action == "craft" and _abode_screen != null and is_instance_valid(_abode_screen) and int(_abode_screen.get("_brew_batch_max_attempts")) > 1:
						_brew_batch_preflight_approved = true
					_on_window_action(_kind, action, args.duplicate(true)),
				pf_cancel_cb
			):
				return
			elif action == "craft" and _abode_screen != null and is_instance_valid(_abode_screen) and int(_abode_screen.get("_brew_batch_max_attempts")) > 1:
				_brew_batch_preflight_approved = true
	var resolved: Dictionary = _WindowRouter.resolve_session_action(session, action, args, _run_barter_tier1_batch)
	if not bool(resolved.get("ok", false)):
		push_warning("window action not allowed: " + action)
		if action in _FIGHT_PREP_ACTIONS and (_fight_prep_edits_in_flight or (_fight != null and _fight.is_fight_prep_open())):
			_finish_fight_prep_edit(action, {"ok": false}, false)
		elif _fight != null and action in _FIGHT_PREP_ACTIONS:
			_fight.set_fight_prep_busy(false)
		return
	_tips.close_all()
	if (
		_talisman_screen != null
		and is_instance_valid(_talisman_screen)
		and _full.visible
		and _full.current() == _talisman_screen
	):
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
	_job.start(session.run.bind(resolved["callable"]))


func _on_window_action_done(result: Dictionary) -> void:
	var ok_r: bool = bool(result.get("ok", false))
	_last_action_line = (
		("ok: " if ok_r else "refused: ")
		+ (str(Array(result.get("lines", [""]))[0]) if not Array(result.get("lines", [])).is_empty() else "")
	)
	var done_action: String = _win_action
	if done_action == "allocate_dao_do_plan":
		if ok_r and session != null:
			var opened_kinds: Array[String] = []
			for raw_nid in Array(result.get("opened_nodes", [])):
				var nd_a: Dictionary = GameQuery.dao_do_node(session, int(raw_nid))
				if not nd_a.is_empty():
					opened_kinds.append(str(nd_a.get("kind", "")))
			if not opened_kinds.is_empty():
				result = result.duplicate()
				result["node_kinds"] = opened_kinds
		elif not ok_r:
			var fail_nid: int = int(result.get("failed_node_id", -1))
			var fail_rsn: String = str(result.get("reason", ""))
			var err_lines: Array = Array(result.get("lines", [])).duplicate()
			if err_lines.is_empty():
				if fail_nid >= 0:
					err_lines.append(
						_tf(
							"ui.dao_do.plan_apply_failed_node",
							"Plan apply aborted at mark #{id}: {reason}",
							{"id": fail_nid, "reason": fail_rsn}
						)
					)
				else:
					err_lines.append(
						_tf(
							"ui.dao_do.plan_apply_failed",
							"Plan apply aborted: {reason}",
							{"reason": fail_rsn}
						)
					)
			result = result.duplicate()
			result["lines"] = err_lines
			if _toast_stack != null:
				_toast_stack.push_toast({"text": str(err_lines[0]), "kind": "warning"})
	elif done_action == "tree_step":
		_tree_lines.append_array(Array(result.get("lines", [])))
		if ok_r and session != null and not _win_args.is_empty():
			var nid_v: int = int(_win_args[0])
			var nd_v: Dictionary = GameQuery.dao_do_node(session, nid_v)
			if not nd_v.is_empty():
				_tree_step_kinds.append(str(nd_v.get("kind", "")))
		if ok_r and not _tree_queue.is_empty():
			_next_tree_step()
			return
		if ok_r and not _tree_mastery_queue.is_empty():
			var pending_m: Dictionary = _tree_mastery_queue.duplicate()
			_tree_mastery_queue.clear()
			_win_action = ""
			_on_window_action("dao_do", "tree_mastery_apply", [pending_m])
			return
		if not ok_r:
			_tree_queue.clear()
			_tree_mastery_queue.clear()
		var batch_kinds: Array[String] = _tree_step_kinds.duplicate()
		_tree_step_kinds.clear()
		result = {
			"ok": ok_r,
			"lines": _tree_lines.slice(-3) if _tree_lines.size() > 3 else _tree_lines,
			"node_kinds": batch_kinds,
		}
	elif done_action == "tree_mastery_apply" and not _tree_step_kinds.is_empty():
		var merged_kinds: Array[String] = _tree_step_kinds.duplicate()
		_tree_step_kinds.clear()
		if ok_r:
			result = result.duplicate()
			result["node_kinds"] = merged_kinds
	_win_action = ""
	var played_action_cues: Array[String] = _audio.on_action_result(done_action, result)
	if done_action == "pledge_great_project" and ok_r:
		_play_gp_sfx("sfx_gp_pledge")
	var action_sfx_played: bool = (
		not played_action_cues.is_empty() or (done_action == "pledge_great_project" and ok_r)
	)
	if not ok_r:
		_audio.play_ui("refusal")
	for sc in [_refining_screen, _talisman_screen]:
		if sc != null and is_instance_valid(sc):
			sc.set_busy(false)
	if done_action == "multi_begin" and ok_r and _full.visible and _full.current() is _TalismanScreen:
		_close_full()
		if _sealing_stop_btn.visible and not _sealing_stop_btn.disabled:
			_sealing_stop_btn.grab_focus()
	if done_action in ["multi_begin", "multi_step", "multi_continue"]:
		var sj_post: Variant = result.get("sealing_job", null)
		if (
			ok_r
			and sj_post is Dictionary
			and not bool(result.get("done", false))
			and not bool(result.get("paused", false))
			and not _multi_stop_latched
			and not _needs_succession()
			and not session.has_pending_event()
			and not session.has_pending_mercy()
			and str(session.pending_blocker().get("kind", "none")) == "none"
		):
			_sealing_auto_countdown = _multi_auto_delay()
		else:
			_sealing_auto_countdown = -1.0
	elif done_action in ["cancel_sealing_job", "multi_end"]:
		_sealing_auto_countdown = -1.0
	if _beasts_win != null and is_instance_valid(_beasts_win):
		_beasts_win.call("set_busy", false)
	if _mat_picker != null and is_instance_valid(_mat_picker):
		_mat_picker.set("busy", false)
	if done_action == "commit_barter" and ok_r and _barter_win != null and is_instance_valid(_barter_win):
		_barter_win.on_barter_committed()
	if done_action == "auction_enter" and ok_r and _win_args.size() > 0:
		_rebuild_places()
		_refresh()
		_open_full("auction", str(_win_args[0]))
		return
	if (
		done_action == "auction_leave"
		and _auction_screen != null
		and is_instance_valid(_auction_screen)
		and _full.visible
		and _full.current() == _auction_screen
	):
		_rebuild_places()
		_refresh()
		_auction_screen.complete_leave(ok_r)
		return
	_rebuild_places()
	_refresh()
	_win.refresh()
	_full.refresh()
	if ok_r and not _pre_action_snap.is_empty() and session != null and not _busy():
		var act_lines: Array[String] = _WindowRouter.collect_action_toasts(
			session, gd, _pre_action_snap, _pre_action_season_idx
		)
		for dl in act_lines:
			_toast_stack.push_toast({"text": dl, "kind": "action"})
		# FP-47 / SJ-09: a bespoke action SFX already confirmed this action on this frame; don't stack toast_notify.
		if not act_lines.is_empty() and not action_sfx_played:
			_audio.play_ui("toast_notify")
	_pre_action_snap = {}
	_pre_action_season_idx = -1
	if done_action == "craft" and _abode_screen != null and is_instance_valid(_abode_screen):
		if int(_abode_screen.get("_brew_batch_remaining")) <= 0:
			_brew_batch_preflight_approved = false
	if (
		done_action in ["auction_bid", "auction_jump_bid", "auction_proxy_bid", "auction_pass"]
		and _auction_screen != null
		and is_instance_valid(_auction_screen)
		and _full.visible
		and _full.current() == _auction_screen
	):
		_auction_screen.on_step_result(done_action, result)
		_full.sync_title()
		if ok_r and bool(result.get("lot_settled", false)) and not played_action_cues.has("auction_won") and session != null and not _busy():
			var st_d: Dictionary = Dictionary(result.get("settlement", {}))
			var pid_s: String = str(GameQuery.player(session).get("id", ""))
			if (
				pid_s != ""
				and str(st_d.get("status", "")).strip_edges().to_lower() == "sold"
				and str(st_d.get("winner_id", "")) == pid_s
			):
				_audio.play_sfx("auction_won")
	if done_action in ["succeed_heir", "succeed_rebirth"] and ok_r:
		_season_earned_achievements.clear()
	consume_newly_earned_achievements(result)
	var lines: Array = Array(result.get("lines", [])).duplicate()
	var loc_action_line: String = _localize_action_line(result)
	if str(result.get("text_key", "")).strip_edges() != "" and loc_action_line != "":
		if lines.is_empty():
			lines.append(loc_action_line)
		else:
			lines[0] = loc_action_line
	_win.show_reply(lines)
	_full.show_reply(lines)
	if (
		done_action == "allocate_dao_do_plan"
		and _dao_do_screen != null
		and is_instance_valid(_dao_do_screen)
	):
		_dao_do_screen.show_plan_apply_result(result)
	if (
		done_action in ["set_art_guard", "reorder_plain_art", "corroborate_discovery_clue", "discard_discovery_clue"]
		and loc_action_line != ""
		and _toast_stack != null
	):
		_toast_stack.push_toast({"text": loc_action_line, "kind": "action" if ok_r else "warning"})
	var closed_map_action: bool = (
		done_action in ["teleport", "blink", "search", "open_abode"]
		and not _win.visible
		and not _full.visible
	)
	if closed_map_action and not ok_r:
		var fail_msg: String = _localize_action_line(result, _t("ui.map.action_refused"))
		_set_turn_note(fail_msg)
		_toast_stack.push_toast({"text": fail_msg, "kind": "warning"})
	elif closed_map_action and ok_r and not lines.is_empty():
		if done_action != "search" or lines.size() == 1:
			_toast_stack.push_toast({"text": _localize_action_line(result, str(lines[0])), "kind": "action"})
			if not action_sfx_played:
				_audio.play_ui("toast_notify")
	if not ok_r and _beasts_win != null and _win.visible and _win.current() == _beasts_win:
		_beasts_win.call("show_refusal", _localize_action_line(result, _t("ui.map.action_refused")))
	var events: Array = Array(result.get("events", []))
	for ev in events:
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "companion_auto_benched":
			_toast_or_note(
				_t(
					"ui.map.auto_benched_under_beast_soul_union",
					{
						"p0":
						str(
							(ev as Dictionary).get(
								"name", (ev as Dictionary).get("beast_name", _t("ui.fight.companion_2"))
							)
						)
					}
				)
			)
	if (
		(
			done_action
			in [
				"custom_forge",
				"named_forge",
				"tier_raise",
				"commission_tier_raise",
				"temper_affixes",
				"elevate_grade",
				"attune_natal",
				"reattune_masterwork_art"
			]
		)
		and _full.visible
		and _full.current() is _RefiningWindow
	):
		(_full.current() as _RefiningWindow).show_attempt_result(
			_WindowRouter.enrich_refining_result(session, done_action, result)
		)
	if bool(result.get("needs_element", false)) and _win.current() is InventoryWindow:
		(_win.current() as InventoryWindow).ask_element(str(_win_args[0]), Array(result.get("options", [])), lines)
	if events.any(func(e): return e is Dictionary and str(e.get("kind", "")) == "tribulation"):
		_open_full("tribulation", "result")
		return
	if (
		done_action in ["quest_start_stage", "challenge_for_sect_head", "enter_evergreen_tournament"]
		and ok_r
		and result.has("fight_view")
		and result.fight_view is Dictionary
		and bool((result.fight_view as Dictionary).get("ok", false))
		and _fight != null
	):
		_pending_post_fight_quest = result.duplicate(true)
		_tips.close_all()
		_win.close_panel()
		_open_fight_screen(result.fight_view as Dictionary, _live_fight_subtitle(result.fight_view as Dictionary), true)
		_update_hint_banner_visibility()
		return
	if done_action in _FIGHT_PREP_ACTIONS:
		var handled_war_room: bool = (
			_fight_prep_edits_in_flight
			or not _prep_toggle_queue.is_empty()
			or not _pending_fight_prep_cancel.is_empty()
			or _pending_confirmed_prep_choice >= 0
			or not _pending_confirmed_prep_action.is_empty()
			or (_fight != null and _fight.is_fight_prep_open())
		)
		if handled_war_room:
			_finish_fight_prep_edit(done_action, result, true)
			return
	if done_action == "glimpse_dao_way" and ok_r:
		_open_way_glimpse_if_pending(false)
		return
	if done_action in ["succeed_heir", "succeed_rebirth"] and ok_r:
		_seen_player = ""
		_hud_portrait_realm_index = -2
		_hud_portrait_src = null
		_clear_frontend_life_flags()
		_autosave_seasons_since = 0
		_close_full()
		_rebuild_places()
		_refresh()
		if not _open_perk_picker_if_pending(false):
			_centre_summary(_t("ui.map.a_new_life"), _append_season_achievement_echo(lines))
		return
	if (
		done_action in ["attempt_ascension", "retire_peacefully"]
		or (done_action == "choose" and bool(result.get("ascension_routed", false)))
	) and ok_r:
		if (
			(done_action == "attempt_ascension" or (done_action == "choose" and bool(result.get("ascension_routed", false))))
			and not bool(result.get("ritual_bypassed", false))
			and result.get("tribulation") is Dictionary
			and not Array((result["tribulation"] as Dictionary).get("waves", [])).is_empty()
		):
			_open_full("tribulation", "result")
			_sync_music_context()
			return
		if _needs_succession():
			_open_full("succession")
			_sync_music_context()
			return
		if _is_ended_playthrough():
			_close_full()
			_sync_music_context()
			_centre_summary(_t("ui.map.this_life_has_ended"), _append_season_achievement_echo(lines))
			return
	if done_action == "end_playthrough" and ok_r:
		_close_full()
		_refresh()
		_centre_summary(_t("ui.map.this_playthrough_has_ended"), _append_season_achievement_echo(lines))
		return
	var ended: bool = events.any(func(e): return e is Dictionary and str(e.get("kind", "")) == "life_ended")
	if ended and _needs_succession():
		_open_full("succession")
		return
	if (done_action == "breakthrough" and ok_r) or ended:
		var bt_succeeded: bool = done_action == "breakthrough" and ok_r and bool(result.get("success", false))
		if bt_succeeded and not ended:
			_audio.trigger_breakthrough_stinger()
			_trigger_map_breakthrough_vfx()
		if done_action == "breakthrough" and ok_r and not ended:
			if _toast_stack != null and loc_action_line != "":
				_toast_stack.push_toast({"text": loc_action_line, "kind": "action" if bt_succeeded else "warning"})
		_maybe_trigger_milestone_payoffs(done_action, result)
		_centre_summary(
			_t("ui.map.this_life_has_ended") if ended else _t("alert.breakthrough.title"),
			_append_season_achievement_echo(lines)
		)
	elif session.has_pending_event() or session.has_pending_mercy():
		_maybe_trigger_breakthrough_stinger(done_action, result)
		_maybe_trigger_milestone_payoffs(done_action, result)
		_show_event()
	elif closed_map_action and ok_r and done_action == "search" and lines.size() > 1:
		_maybe_trigger_milestone_payoffs(done_action, result)
		_centre_summary(_t("ui.places.search_wilds_btn"), lines)
	else:
		_maybe_trigger_breakthrough_stinger(done_action, result)
		_maybe_trigger_milestone_payoffs(done_action, result)
	_sync_music_context()


func _on_window_visibility() -> void:
	if _win.visible:
		_panel.close_panel()
		_places.close_panel()
		_people_list.visible = false
		_tips.close_all()
	_sync_map_blocked_rects()
	_position_alert_row.call_deferred()
	_update_hint_banner_visibility()
	_sync_music_context()


func _run_barter_tier1_batch(npc_id: String, side: String, item_id: String, qty: int, flags: Dictionary) -> Dictionary:
	return _WindowRouter.run_barter_tier1_batch(session, _loc(), npc_id, side, item_id, qty, flags)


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


func _on_window_shown(kind: String, subject: String) -> void:
	if _tips != null:
		_tips.close_all()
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
		_on_news_window_opened()
		_attach_news_gp_links.call_deferred()
	_sync_music_context()
	_position_alert_row.call_deferred()


func _on_window_closed() -> void:
	_audio.play_ui("window_close")
	_invalidate_barter_appraisal(false)
	_map.set_selected_province(0)
	_sync_map_blocked_rects()
	if _wiki_suspended_full:
		_wiki_suspended_full = false
		if _full != null and _full.has_suspended_screen():
			_full.visible = true
			_set_zones_shown(false)
			_sync_full_header_resources()
			_position_alert_row()
			_update_hint_banner_visibility()
			_refresh_onboarding_hint()
			_sync_music_context()
			return
		_set_zones_shown(true)
	_sync_music_context()
	_position_alert_row()
	_update_hint_banner_visibility()
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()
	if session == null and not _job_busy() and not _menu.visible:
		_open_title_screen()


## Builds a carved Rosewood-and-Brass framed icon button for the top bar ("wiki" scroll/book or "menu" bars).
func _make_topbar_icon_button(icon_kind: String, tip: String) -> Button:
	var b := Button.new()
	_W.ctl(
		b,
		{
			"min": Vector2(40, 40),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": tip,
			"a11y": _t("ui.map.wiki") if icon_kind == "wiki" else _t("ui.map.game_menu")
		}
	)
	var base := _W.sb(Color("#24150E"), Color("#C9A25A"), 2, 5)
	var hov := _W.sb_dup(base, Color("#392216"), Color("#F6DC8A"))
	b.add_theme_stylebox_override(&"normal", base)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"focus", hov)
	b.add_theme_stylebox_override(&"pressed", _W.sb_dup(base, Color("#1B100A"), Color("#E8C87A")))
	var glyph := Control.new()
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(
		func():
			var c: Vector2 = glyph.size * 0.5
			var brass: Color = Color("#F6DC8A") if (b.is_hovered() or b.has_focus()) else Color("#E8D9B5")
			var trim := Color("#C9A25A")
			if icon_kind == "wiki":
				for rx in [-9, 1]:
					glyph.draw_rect(Rect2(c + Vector2(rx, -7), Vector2(8, 14)), Color("#3B2418"))
					glyph.draw_rect(Rect2(c + Vector2(rx, -7), Vector2(8, 14)), brass, false, 1.5)
				glyph.draw_line(c + Vector2(0, -8), c + Vector2(0, 8), trim, 1.6, true)
				for dy in [-3.0, 0.5, 4.0]:
					glyph.draw_line(c + Vector2(-7, dy), c + Vector2(-3, dy), trim, 1.2)
					glyph.draw_line(c + Vector2(3, dy), c + Vector2(7, dy), trim, 1.2)
			else:
				for dy in [-6.0, 0.0, 6.0]:
					glyph.draw_line(c + Vector2(-8.5, dy), c + Vector2(8.5, dy), brass, 2.2, true)
					glyph.draw_circle(c + Vector2(-9.5, dy), 1.5, trim, true, -1.0, true)
					glyph.draw_circle(c + Vector2(9.5, dy), 1.5, trim, true, -1.0, true)
	)
	for sig in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
		sig.connect(glyph.queue_redraw)
	b.add_child(glyph)
	return b


## Styles a bottom Z4 toolbar button so active map modes show a vivid 2 px bright antique-gold underline (`#F0C96E`)
## distinct from inactive buttons and overlay toggles.
func _style_z4_button(b: Button, is_toggle: bool, is_map_mode: bool = false) -> void:
	var norm := _W.sb(Color("#22140D"), Color("#7D5F33"), 1, 3, 7.0, 4.0)
	var prs_bg: Color = Color("#52321A") if is_map_mode else (Color("#362115") if is_toggle else Color("#1C100B"))
	var prs_bd: Color = Color("#F0C96E") if is_map_mode else (Color("#B68F48") if is_toggle else Color("#F6DC8A"))
	var prs := _W.sb_dup(norm, prs_bg, prs_bd, 1)
	if is_map_mode:
		prs.border_width_left = 1
		prs.border_width_right = 1
		prs.border_width_top = 1
		prs.border_width_bottom = 2
	_W.apply_btn_styles(
		b,
		norm,
		_W.sb_dup(norm, Color("#362116"), Color("#DFB967")),
		prs,
		null,
		false,
		{
			"c": Color("#D8C9A6") if (is_toggle or is_map_mode) else Color("#E8D9B5"),
			"h": Color("#FFF3D0"),
			"p": Color("#FFF8E0"),
			"hp": Color("#FFF8E0"),
		}
	)
	if is_map_mode and b.get_node_or_null("ActiveAccentBar") == null:
		var accent := Control.new()
		accent.name = "ActiveAccentBar"
		accent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.draw.connect(
			func():
				var is_active: bool = b.button_pressed if b.toggle_mode else (_map != null and _map.is_region_zoom())
				if not is_active or accent.size.x < 8.0 or accent.size.y < 8.0:
					return
				accent.draw_rect(Rect2(2.0, accent.size.y - 2.0, accent.size.x - 4.0, 2.0), Color("#F0C96E"))
				accent.draw_line(
					Vector2(3.0, accent.size.y - 2.5),
					Vector2(accent.size.x - 3.0, accent.size.y - 2.5),
					Color("#FFF3B8", 0.85),
					1.0
				)
		)
		if b.toggle_mode:
			b.toggled.connect(func(_on: bool): accent.queue_redraw())
		b.add_child(accent)


## Returns the safe top-center Y coordinate directly beneath [FullScreenHost]'s title bar (clear of top-right controls
## and bottom workbench/auction/succession commit footers).
func _full_overlay_top_y() -> float:
	var fallback_y: float = BAR_TOP + _bar_h + 20.0 + 44.0
	if _full == null or not is_instance_valid(_full) or not _full.visible:
		return fallback_y
	var top_bar: Control = _full.find_child("FullScreenTopBar", true, false) as Control
	if top_bar != null and is_instance_valid(top_bar):
		var tb_h: float = maxf(top_bar.size.y, top_bar.get_combined_minimum_size().y)
		var tb_bottom: float = top_bar.get_global_rect().end.y
		if tb_bottom > _full.offset_top + 16.0:
			return tb_bottom + 6.0
		if tb_h > 16.0:
			return _full.offset_top + 4.0 + tb_h + 6.0
	return maxf(fallback_y, _full.offset_top + 46.0)


## Computes horizontal/vertical bounds of the visible tab strip inside a full-screen workbench (Refining/Talismans)
## so top-docked hints never intersect clickable workbench tabs.
func _full_screen_tab_strip_bounds(screen: Control) -> Dictionary:
	if screen == null or not is_instance_valid(screen):
		return {}
	var strip: Control = screen.find_child("WorkbenchTabs", true, false) as Control
	if strip == null:
		strip = screen.find_child("TabBar", true, false) as Control
	if strip == null or not is_instance_valid(strip) or not strip.is_visible_in_tree():
		return {}
	var right_x: float = 0.0
	var top_y: float = INF
	var bot_y: float = 0.0
	var btn_map_v: Variant = strip.get_meta(&"tab_buttons", null)
	if btn_map_v is Dictionary:
		for bk in (btn_map_v as Dictionary):
			var btn: Control = (btn_map_v as Dictionary)[bk] as Control
			if btn == null or not is_instance_valid(btn) or not btn.visible:
				continue
			var r: Rect2 = btn.get_global_rect()
			if r.size.x > 0.0:
				right_x = maxf(right_x, r.end.x)
				top_y = minf(top_y, r.position.y)
				bot_y = maxf(bot_y, r.end.y)
	if right_x <= 0.0:
		var sr: Rect2 = strip.get_global_rect()
		var min_sz: Vector2 = strip.get_combined_minimum_size()
		if min_sz.x > 0.0:
			right_x = sr.position.x + min_sz.x
			top_y = sr.position.y
			bot_y = sr.position.y + maxf(min_sz.y, sr.size.y)
	if right_x <= 0.0:
		return {}
	return {"right_x": right_x, "top_y": top_y, "bot_y": bot_y}


## Positions [_hint_banner] on an allowed full screen so it never overlaps clickable tabs or headers:
## - Abode: centered cleanly below the sticky header (clear of SectionJumpBar at every scroll position).
## - Refining / Talismans: right-aligned in the empty upper-right lane beside the tab strip (or above/below on narrow viewports).
## - Đạo Đồ: centered cleanly below the D1 toolbar over the upper sky canvas.
func _layout_full_screen_hint_banner(vw: float, compact_h: bool, base_top_y: float) -> float:
	_hint_banner.set_compact(compact_h)
	_hint_banner.anchor_top = 0.0
	_hint_banner.anchor_bottom = 0.0
	_hint_banner.grow_vertical = Control.GROW_DIRECTION_END
	var fk: String = _active_full_screen_kind()
	var cur_screen: Control = _full.current() if (_full != null and is_instance_valid(_full)) else null
	var col_left: float = 16.0
	var col_right: float = vw - 16.0
	if cur_screen != null and is_instance_valid(cur_screen):
		var cur_r: Rect2 = cur_screen.get_global_rect()
		if cur_r.size.x > 200.0:
			col_left = clampf(cur_r.position.x, 16.0, vw - 16.0)
			col_right = clampf(cur_r.end.x, col_left + 200.0, vw - 16.0)
	var hy: float = base_top_y
	var max_hw: float = maxf(280.0, minf(640.0 if compact_h else 720.0, vw - 220.0))
	var pref_hw: float = minf(max_hw, 560.0 if compact_h else 640.0)
	var hx: float = clampf((vw - pref_hw) * 0.5, 16.0, maxf(16.0, vw - pref_hw - 16.0))
	var hw: float = pref_hw
	var hh: float = 34.0 if compact_h else 38.0
	if fk in ["refining", "talismans"]:
		var tb: Dictionary = _full_screen_tab_strip_bounds(cur_screen)
		var tabs_right: float = float(tb.get("right_x", 0.0))
		var tabs_top: float = float(tb.get("top_y", INF))
		var tabs_bot: float = float(tb.get("bot_y", 0.0))
		var clear_left: float = maxf(col_left + 12.0, tabs_right + 12.0) if tabs_right > col_left else (col_left + 12.0)
		var clear_right: float = minf(vw - 16.0, col_right - 8.0)
		var avail_right: float = clear_right - clear_left
		if avail_right >= 280.0:
			max_hw = minf(560.0 if compact_h else 640.0, avail_right)
			pref_hw = minf(max_hw, 480.0 if compact_h else 560.0)
			_hint_banner.custom_minimum_size.x = pref_hw
			_hint_banner.sync_layout_height()
			var h_sz_r: Vector2 = _hint_banner.get_combined_minimum_size()
			hw = clampf(maxf(h_sz_r.x, pref_hw), 280.0, max_hw)
			hh = maxf(34.0 if compact_h else 38.0, h_sz_r.y)
			hx = clampf(clear_right - hw, clear_left, maxf(clear_left, vw - hw - 16.0))
		else:
			_hint_banner.custom_minimum_size.x = pref_hw
			_hint_banner.sync_layout_height()
			var h_sz_n: Vector2 = _hint_banner.get_combined_minimum_size()
			hw = clampf(maxf(h_sz_n.x, pref_hw), 280.0, max_hw)
			hh = maxf(34.0 if compact_h else 38.0, h_sz_n.y)
			hx = clampf((vw - hw) * 0.5, 16.0, maxf(16.0, vw - hw - 16.0))
			if tabs_bot > 0.0 and base_top_y + hh > tabs_top - 4.0:
				hy = tabs_bot + 6.0
	else:
		if fk in ["dao_do", "abode"] and cur_screen != null and cur_screen is GameWindow:
			var hdr: Control = (cur_screen as GameWindow).header
			if hdr != null and is_instance_valid(hdr) and hdr.visible:
				var hdr_end_y: float = hdr.get_global_rect().end.y
				if hdr_end_y > base_top_y:
					hy = hdr_end_y + 8.0
		_hint_banner.custom_minimum_size.x = pref_hw
		_hint_banner.sync_layout_height()
		var h_sz: Vector2 = _hint_banner.get_combined_minimum_size()
		hw = clampf(maxf(h_sz.x, pref_hw), 280.0, max_hw)
		hh = maxf(34.0 if compact_h else 38.0, h_sz.y)
		hx = clampf((vw - hw) * 0.5, 16.0, maxf(16.0, vw - hw - 16.0))
	_hint_banner.offset_left = hx
	_hint_banner.offset_right = hx + hw
	_hint_banner.offset_top = hy
	_hint_banner.offset_bottom = hy + hh
	return maxf(base_top_y, _hint_banner.offset_bottom + 6.0)


## Centres Z4 along the bottom edge while keeping at least a 16 px clear gap from Z3 (left) and Z5 End Turn (right).
## When a full screen is open, docks allowed onboarding hints and gameplay toasts clear of workbench tabs,
## bottom workbench/auction/succession commit footers, and top-right controls.
func _layout_bottom_toolbar() -> void:
	if not is_inside_tree():
		return
	_update_hint_banner_visibility()
	var vw: float = get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var full_active: bool = _full != null and _full.visible and not _full.is_exiting()
	if full_active:
		var top_y: float = _full_overlay_top_y()
		if _hint_banner != null and _hint_banner.visible:
			top_y = _layout_full_screen_hint_banner(vw, _is_compact_height(), top_y)
		if _toast_stack != null:
			_toast_stack.compact = vw < float(Array(_cfg.get("compact_below", [1600, 900]))[0])
			_toast_stack.anchor_top = 0.0
			_toast_stack.anchor_bottom = 0.0
			_toast_stack.grow_vertical = Control.GROW_DIRECTION_END
			_toast_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
			var tw: float = _toast_stack.card_width()
			var tx: float = clampf((vw - tw) * 0.5, 16.0, maxf(16.0, vw - tw - 16.0))
			_toast_stack.offset_left = tx
			_toast_stack.offset_right = tx + tw
			_toast_stack.offset_top = top_y
			_toast_stack.offset_bottom = top_y
		_layout_turn_note_banner()
		_sync_map_blocked_rects()
		return
	var min_x: float = _z3.offset_right + 16.0
	var max_x: float = vw + _z5.offset_left - 16.0
	var avail_z4: float = maxf(0.0, max_x - min_x)
	_z4_modes_row.add_theme_constant_override("separation", 4)
	_z4_controls_row.add_theme_constant_override("separation", 4)
	var modes_sz: Vector2 = _z4_modes_row.get_combined_minimum_size()
	var ctrl_sz: Vector2 = _z4_controls_row.get_combined_minimum_size()
	var single_w_4: float = modes_sz.x + 4.0 + ctrl_sz.x
	var use_two_rows: bool = false
	if avail_z4 > 0.0 and single_w_4 > avail_z4:
		_z4_modes_row.add_theme_constant_override("separation", 2)
		_z4_controls_row.add_theme_constant_override("separation", 2)
		modes_sz = _z4_modes_row.get_combined_minimum_size()
		ctrl_sz = _z4_controls_row.get_combined_minimum_size()
		if modes_sz.x + 2.0 + ctrl_sz.x > avail_z4:
			use_two_rows = true
			_z4_modes_row.add_theme_constant_override("separation", 4)
			_z4_controls_row.add_theme_constant_override("separation", 4)
			modes_sz = _z4_modes_row.get_combined_minimum_size()
			ctrl_sz = _z4_controls_row.get_combined_minimum_size()
			if maxf(modes_sz.x, ctrl_sz.x) > avail_z4:
				_z4_modes_row.add_theme_constant_override("separation", 2)
				_z4_controls_row.add_theme_constant_override("separation", 2)
				modes_sz = _z4_modes_row.get_combined_minimum_size()
				ctrl_sz = _z4_controls_row.get_combined_minimum_size()
	var z4_sep: int = 4 if (use_two_rows or single_w_4 <= avail_z4 or avail_z4 <= 0.0) else 2
	_z4.vertical = use_two_rows
	_z4.add_theme_constant_override("separation", z4_sep)
	var z4_w: float = maxf(modes_sz.x, ctrl_sz.x) if use_two_rows else (modes_sz.x + float(z4_sep) + ctrl_sz.x)
	var z4_h: float = (
		(modes_sz.y + float(z4_sep) + ctrl_sz.y)
		if use_two_rows
		else maxf(38.0, maxf(modes_sz.y, ctrl_sz.y))
	)
	if z4_w <= 0.0:
		return
	var left_x: float = maxf(min_x, minf((vw - z4_w) * 0.5, max_x - z4_w))
	_z4.offset_left = left_x
	_z4.offset_right = left_x + z4_w
	_z4.offset_bottom = -16.0
	_z4.offset_top = -16.0 - z4_h
	var clamp_x := func(w: float) -> float:
		return clampf(left_x + (z4_w - w) * 0.5, maxf(16.0, min_x), maxf(16.0, minf(vw - w - 16.0, max_x - w)))
	var stack_top: float = _z4.offset_top
	if _mode_legend != null and _mode_legend.visible:
		var leg_sz: Vector2 = _mode_legend.get_combined_minimum_size()
		var leg_w: float = maxf(120.0, leg_sz.x)
		var leg_h: float = maxf(24.0, leg_sz.y)
		var leg_x: float = maxf(min_x, minf(left_x + (z4_w - leg_w) * 0.5, max_x - leg_w))
		_mode_legend.offset_left = leg_x
		_mode_legend.offset_right = leg_x + leg_w
		_mode_legend.offset_bottom = stack_top - 6.0
		_mode_legend.offset_top = _mode_legend.offset_bottom - leg_h
		stack_top = _mode_legend.offset_top
	if _hint_banner != null and _hint_banner.visible:
		_hint_banner.anchor_top = 1.0
		_hint_banner.anchor_bottom = 1.0
		_hint_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var compact_h: bool = _is_compact_height()
		var win_compact: bool = compact_h and _win != null and _win.visible
		_hint_banner.set_compact(compact_h)
		var in_overlay_footer: bool = _fight != null and _fight.visible and _fight.is_fight_prep_open()
		var avail_hw: float = (vw - 32.0) if in_overlay_footer else (max_x - min_x)
		var cap_hw: float = 600.0 if win_compact else 760.0
		var max_hw: float = maxf(280.0, minf(cap_hw, avail_hw))
		var pref_hw: float = minf(max_hw, 560.0 if win_compact else 640.0)
		_hint_banner.custom_minimum_size.x = pref_hw
		_hint_banner.sync_layout_height()
		var h_sz: Vector2 = _hint_banner.get_combined_minimum_size()
		var hw: float = clampf(maxf(h_sz.x, pref_hw), 280.0, max_hw)
		var hh: float = maxf(34.0 if compact_h else 38.0, h_sz.y)
		var hx: float = (
			clampf((vw - hw) * 0.5, 16.0, maxf(16.0, vw - hw - 16.0))
			if in_overlay_footer
			else float(clamp_x.call(hw))
		)
		_hint_banner.offset_left = hx
		_hint_banner.offset_right = hx + hw
		var h_bottom: float = -10.0 if in_overlay_footer else (stack_top - 8.0)
		_hint_banner.offset_bottom = h_bottom
		_hint_banner.offset_top = _hint_banner.offset_bottom - hh
		if not in_overlay_footer:
			stack_top = _hint_banner.offset_top
	if _gp_banner != null and _gp_banner.visible:
		var max_bw: float = maxf(320.0, minf(760.0, max_x - min_x))
		var target_bw: float = clampf(minf(max_bw, 660.0), 320.0, max_bw)
		_gp_banner.custom_minimum_size = Vector2(target_bw, 0.0)
		_gp_banner_label.custom_minimum_size.x = maxf(180.0, target_bw - 260.0)
		var b_sz: Vector2 = _gp_banner.get_combined_minimum_size()
		var bw: float = clampf(maxf(b_sz.x, target_bw), 320.0, max_bw)
		var bh: float = clampf(b_sz.y, 44.0, 68.0)
		var bx: float = clamp_x.call(bw)
		var gap_b: float = 6.0 if stack_top < _z4.offset_top else 8.0
		_gp_banner.offset_left = bx
		_gp_banner.offset_right = bx + bw
		_gp_banner.offset_bottom = stack_top - gap_b
		_gp_banner.offset_top = _gp_banner.offset_bottom - bh
		stack_top = _gp_banner.offset_top
	if _toast_stack != null:
		_toast_stack.compact = vw < float(Array(_cfg.get("compact_below", [1600, 900]))[0])
		_toast_stack.anchor_top = 1.0
		_toast_stack.anchor_bottom = 1.0
		_toast_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_toast_stack.alignment = BoxContainer.ALIGNMENT_END
		var tw: float = _toast_stack.card_width()
		var tx: float = clamp_x.call(tw)
		var tb: float = stack_top - (8.0 if stack_top < _z4.offset_top else 10.0)
		_toast_stack.offset_left = tx
		_toast_stack.offset_right = tx + tw
		_toast_stack.offset_bottom = tb
		_toast_stack.offset_top = tb
	_layout_turn_note_banner()
	_sync_map_blocked_rects()


## Attaches a compact bottom-right hotkey badge pill to Z2 button [param b] (shown in compact icon-rail mode).
func _attach_hotkey_badge(b: Button, key_str: String) -> Control:
	var old: Node = b.get_node_or_null("HotkeyBadge")
	if old != null:
		b.remove_child(old)
		old.queue_free()
	var pill := _W.panel(null, _W.sb(Color("#160D08", 0.92), Color("#A88444"), 1, 2, 3.0, 0.0), "HotkeyBadge")
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pill.offset_right = -2
	pill.offset_bottom = -2
	pill.offset_left = -18
	pill.offset_top = -15
	pill.visible = false
	_W.ctl(
		_W.lbl(pill, key_str, 9, Color("#F6DC8A")),
		{"halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	b.add_child(pill)
	return pill


## Styles a Z2 navigation rail button for either compact carved brass-medallion icon rail or crisp full rail.
func _style_z2_button(b: Button, compact_icon: bool) -> void:
	var norm := _W.sb(
		Color("#24150E", 0.95),
		Color("#B68F48") if compact_icon else Color("#8C6A36"),
		2 if compact_icon else 1,
		5 if compact_icon else 3,
		4.0 if compact_icon else 8.0,
		4.0
	)
	var hov := _W.sb_dup(norm, Color("#392216", 0.98), Color("#F6DC8A"))
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"focus", hov)
	b.add_theme_stylebox_override(&"pressed", _W.sb_dup(norm, Color("#1B100A", 0.98), Color("#DFB967")))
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
	var compact_rail: bool = vw < float(_wcfg.get("compact_width", 1500))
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
	var visible_divs: int = 0
	for div_c in _z2_dividers:
		if div_c != null and is_instance_valid(div_c):
			div_c.visible = not compact_rail
			div_c.custom_minimum_size = Vector2(rail_w, 6.0)
			if div_c.visible:
				visible_divs += 1
	for kind in _win_buttons:
		var b: Button = _win_buttons[kind]
		var meta: Dictionary = _win_btn_meta.get(kind, {})
		var label: String = str(meta.get("label", kind))
		var key_str: String = str(meta.get("key", ""))
		var built: bool = bool(meta.get("built", true))
		var badge: Control = meta.get("badge", null) as Control
		_style_z2_button(b, compact_rail)
		b.custom_minimum_size = Vector2(btn_w, btn_h)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if compact_rail else HORIZONTAL_ALIGNMENT_LEFT
		b.alignment = b.icon_alignment
		b.add_theme_constant_override("icon_max_width", 26 if compact_rail else 24)
		var tip_txt: String = ("%s (%s)" % [label, key_str]) if key_str != "" else label
		b.text = "" if compact_rail else (label + ((" (%s)" % key_str) if built and key_str != "" else ""))
		if compact_rail:
			b.accessibility_name = tip_txt
		if built:
			TooltipLayer.set_tip(b, tip_txt if compact_rail else "")
		if badge != null:
			badge.visible = compact_rail and built and key_str != ""
		if b.visible:
			visible_btns += 1
	if _z2_outliner_btn != null and is_instance_valid(_z2_outliner_btn):
		_z2_outliner_btn.visible = compact_rail
		if compact_rail:
			var out_open: bool = _outliner.is_open()
			_style_z2_button(_z2_outliner_btn, true)
			if out_open:
				var act_sb := _W.sb(Color("#3B2415", 0.98), Color("#F6DC8A"), 2, 5, 4.0, 4.0)
				_z2_outliner_btn.add_theme_stylebox_override(&"normal", act_sb)
				_z2_outliner_btn.add_theme_stylebox_override(&"pressed", act_sb)
			_z2_outliner_btn.set_pressed_no_signal(out_open)
			_z2_outliner_btn.custom_minimum_size = Vector2(btn_w, btn_h)
			_z2_outliner_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_z2_outliner_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
			_z2_outliner_btn.add_theme_constant_override("icon_max_width", 26)
			_z2_outliner_btn.text = ""
			var out_lbl: String = _t("ui.outliner.outliner")
			_z2_outliner_btn.accessibility_name = out_lbl
			TooltipLayer.set_tip(_z2_outliner_btn, out_lbl)
			if _z2_outliner_badge != null and is_instance_valid(_z2_outliner_badge):
				_z2_outliner_badge.visible = true
			visible_btns += 1
		elif _z2_outliner_badge != null and is_instance_valid(_z2_outliner_badge):
			_z2_outliner_badge.visible = false
	var rows_n: int = int(ceil(float(visible_btns) / float(cols_n))) if visible_btns > 0 else 0
	var total_rows: int = rows_n + (visible_divs if not compact_rail else 0)
	_z2_box.offset_bottom = (
		_z2_box.offset_top
		+ float(rows_n) * btn_h
		+ (float(visible_divs) * 6.0 if not compact_rail else 0.0)
		+ float(maxi(0, total_rows - 1)) * float(sep)
	)
	if _outliner_plate != null:
		var show_plate: bool = _z2_box.visible and (not compact_rail or _outliner.is_open())
		_outliner_plate.visible = show_plate
		var out_w: float = 228.0
		_outliner_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_outliner_plate.grow_vertical = Control.GROW_DIRECTION_END
		_outliner_plate.offset_right = -16.0
		_outliner_plate.offset_left = -16.0 - out_w
		_outliner_plate.offset_top = _z2_box.offset_bottom + 6.0
		var vh: float = get_viewport_rect().size.y
		var z5_h: float = _z5.size.y if (_z5 != null and _z5.size.y > 0.0) else 108.0
		var avail_h: float = (
			maxf(0.0, (vh - maxf(132.0, z5_h + 24.0)) - _outliner_plate.offset_top) if vh > 0.0 else 480.0
		)
		var stack_min_h: float = (
			_outliner_stack.get_combined_minimum_size().y
			if _outliner_stack != null
			else _outliner.get_combined_minimum_size().y
		)
		_outliner_plate.offset_bottom = (
			_outliner_plate.offset_top
			+ minf(
				maxf(_outliner_plate.get_combined_minimum_size().y, stack_min_h + 14.0),
				avail_h
			)
		)
	_position_music_player()
	_position_alert_row.call_deferred()
	_update_map_safe_margins()
	_sync_map_blocked_rects()


## Docks the HUD Music Player cleanly centered vertically inside the empty Z1 top-bar fretwork zone
## just left of the Date/Season cartouche (zero floating widgets over the NE map ocean).
func _position_music_player() -> void:
	if not is_inside_tree() or _music_player == null:
		return
	var vw: float = get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var compact_720: bool = _is_compact()
	_music_player.set_topbar_docked(true, compact_720)
	var right_x: float = vw - 16.0 - 290.0
	if _cartouche != null and _cartouche.is_inside_tree() and _cartouche.size.x > 0.0:
		right_x = _cartouche.get_global_rect().position.x - 10.0
	elif _z1 != null:
		var est_cart_w: float = maxf(170.0, _cartouche.custom_minimum_size.x) if _cartouche != null else 180.0
		right_x = vw - 16.0 - 8.0 - 88.0 - 6.0 - est_cart_w - 10.0
	var left_bound: float = 28.0
	if _z1_boxes != null and _z1_boxes.is_inside_tree() and _z1_boxes.size.x > 0.0:
		left_bound = _z1_boxes.get_global_rect().end.x + 10.0
	var avail_gap: float = right_x - left_bound
	if not compact_720 and avail_gap > 0.0 and avail_gap < MusicPlayerWidget.DOCKED_WIDTH:
		_music_player.set_topbar_docked(true, true)
	var w: float = _music_player.preferred_width()
	var target_right_x: float = right_x
	var target_left_x: float = target_right_x - w
	if target_left_x < left_bound and not _music_player.is_volume_open():
		target_left_x = left_bound
		target_right_x = target_left_x + minf(w, maxf(MusicPlayerWidget.DOCKED_HEIGHT, right_x - left_bound))
	var top_y: float = BAR_TOP + maxf(2.0, (_bar_h - MusicPlayerWidget.DOCKED_HEIGHT) * 0.5)
	_music_player.offset_top = top_y
	_music_player.offset_bottom = top_y + MusicPlayerWidget.DOCKED_HEIGHT
	_music_player.offset_right = target_right_x - vw
	_music_player.offset_left = target_left_x - vw
	_music_player.reset_size()


func _on_music_player_layout_changed(_expanded: bool) -> void:
	_position_music_player()
	_position_alert_row.call_deferred()
	_sync_map_blocked_rects.call_deferred()


## Sends exact HUD safe insets (top bar + cartouche overhang, right nav rail, bottom toolbar, left margin) to MapView
## so continent fit zoom keeps Băng Tâm Các clear below Z1 and the eastern coast clear of the right rail.
func _update_map_safe_margins() -> void:
	if _map == null:
		return
	_map.set_safe_margins(
		16.0,
		BAR_TOP + _bar_h + float(_cfg.get("cartouche_overhang", 12)) + 6.0,
		(107.0 if _rail_compact else 220.0) + 24.0,
		64.0
	)


## Polishes Z5 End Turn card with carved Rosewood-and-Brass corner trim, sleek Focus dropdown, and bevelled cinnabar seal.
func _style_z5_end_turn() -> void:
	_z5.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#22140D", 0.96), Color("#C9A25A"), 2, 4, 10.0, 8.0, 8, Color(0.05, 0.03, 0.02, 0.62))
	)
	if _z5.get_node_or_null("CornerTrim") == null:
		var trim := Control.new()
		trim.name = "CornerTrim"
		trim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trim.draw.connect(
			func():
				var r := Rect2(Vector2.ZERO, trim.size)
				if r.size.x < 24.0 or r.size.y < 24.0:
					return
				trim.draw_rect(r.grow(-4.0), Color("#D9B368", 0.56), false, 1.0)
				trim.draw_line(Vector2(5.0, 4.0), Vector2(r.size.x - 5.0, 4.0), Color("#F6DC8A", 0.34), 1.0)
				var col := Color("#E8C87A", 0.92)
				var arm := 10.0
				var m := 3.0
				for pt in [
					[Vector2(m, m), Vector2(m + arm, m), Vector2(m, m + arm)],
					[Vector2(r.size.x - m, m), Vector2(r.size.x - m - arm, m), Vector2(r.size.x - m, m + arm)],
					[Vector2(m, r.size.y - m), Vector2(m + arm, r.size.y - m), Vector2(m, r.size.y - m - arm)],
					[
						Vector2(r.size.x - m, r.size.y - m),
						Vector2(r.size.x - m - arm, r.size.y - m),
						Vector2(r.size.x - m, r.size.y - m - arm)
					]
				]:
					trim.draw_line(pt[0], pt[1], col, 1.8)
					trim.draw_line(pt[0], pt[2], col, 1.8)
		)
		_z5.add_child(trim)
	var foc_norm := _W.sb(Color("#180F0A", 0.95), Color("#8C6A36"), 1, 3, 10.0, 5.0)
	var foc_hov := _W.sb_dup(foc_norm, Color("#2D1B12"), Color("#E8C87A"))
	_focus.add_theme_stylebox_override(&"normal", foc_norm)
	_focus.add_theme_stylebox_override(&"hover", foc_hov)
	_focus.add_theme_stylebox_override(&"focus", foc_hov)
	_focus.add_theme_stylebox_override(&"pressed", foc_norm)
	_W.ctl(_focus, {"fc": Color("#EDE0C2"), "fs": 14})
	_focus.add_theme_color_override(&"font_hover_color", Color("#FFF4D4"))
	var seal_norm := _W.sb(Color("#8A1A1C"), Color("#DFB967"), 2, 3, -1.0, -1.0, 3, Color(0.06, 0.02, 0.02, 0.55))
	var seal_hov := _W.sb_dup(seal_norm, Color("#A32225"), Color("#F6DC8A"))
	_end_turn.add_theme_stylebox_override(&"normal", seal_norm)
	_end_turn.add_theme_stylebox_override(&"hover", seal_hov)
	_end_turn.add_theme_stylebox_override(&"focus", seal_hov)
	_end_turn.add_theme_stylebox_override(&"pressed", _W.sb_dup(seal_norm, Color("#6B1214"), Color("#C9A25A")))
	# Native Button text stays transparent while preserving `_end_turn.text` for accessibility & tests;
	# `EndTurnContentCenter` renders the season blossom icon right beside the centered label.
	for fk in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_disabled_color"
	]:
		_end_turn.add_theme_color_override(fk, Color(0, 0, 0, 0))
	_sync_end_turn_visual()
	if _end_turn.get_node_or_null("SealBevel") == null:
		var bevel := Control.new()
		bevel.name = "SealBevel"
		bevel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bevel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bevel.draw.connect(
			func():
				var s: Vector2 = bevel.size
				if s.x < 16.0 or s.y < 16.0:
					return
				bevel.draw_rect(Rect2(3.0, 3.0, s.x - 6.0, s.y - 6.0), Color("#E8C87A", 0.42), false, 1.0)
				bevel.draw_line(Vector2(3, 3), Vector2(s.x - 3, 3), Color(1.0, 0.90, 0.68, 0.36), 1.0)
				bevel.draw_line(Vector2(3, 3), Vector2(3, s.y - 3), Color(1.0, 0.90, 0.68, 0.22), 1.0)
				bevel.draw_line(Vector2(3, s.y - 3), Vector2(s.x - 3, s.y - 3), Color(0.14, 0.02, 0.02, 0.50), 1.2)
				bevel.draw_line(Vector2(s.x - 3, 3), Vector2(s.x - 3, s.y - 3), Color(0.14, 0.02, 0.02, 0.38), 1.2)
		)
		_end_turn.add_child(bevel)


## Mirrors `_end_turn.text` and state into the centered icon+label row inside `_end_turn`.
func _sync_end_turn_visual() -> void:
	if _end_turn_lbl != null:
		_end_turn_lbl.text = _end_turn.text
		var col: Color = (
			Color("#B8A890")
			if _end_turn.disabled
			else (Color("#FFF9EA") if (_end_turn.is_hovered() or _end_turn.has_focus()) else Color("#F6EFE0"))
		)
		_end_turn_lbl.add_theme_color_override(&"font_color", col)
	if _end_turn_icon_rect != null:
		_end_turn_icon_rect.modulate = Color(1.0, 1.0, 1.0, 0.55) if _end_turn.disabled else Color.WHITE


## Updates the transient Z5 status / error banner anchored 8 px above `_z5`.
func _set_turn_note(text: String) -> void:
	_turn_note.text = text
	var show_note: bool = text != ""
	_turn_note.visible = show_note
	_turn_note_panel.visible = show_note and (_z5 == null or _z5.visible)
	if _turn_note_panel.visible:
		_layout_turn_note_banner()
		_layout_turn_note_banner.call_deferred()


## Positions `_turn_note_panel` cleanly 8 px above the Z5 End-Turn frame so status messages never collide with it.
func _layout_turn_note_banner() -> void:
	if not is_inside_tree() or _turn_note_panel == null or _z5 == null:
		return
	var z5_h: float = maxf(
		maxf(_z5.size.y, _z5.get_combined_minimum_size().y),
		maxf(108.0, absf(_z5.offset_bottom - _z5.offset_top))
	)
	var banner_bottom: float = _z5.offset_bottom - z5_h - 8.0
	_turn_note_panel.offset_right = _z5.offset_right
	_turn_note_panel.offset_left = _z5.offset_left
	var note_h: float = maxf(28.0, _turn_note_panel.get_combined_minimum_size().y)
	_turn_note_panel.offset_bottom = banner_bottom
	_turn_note_panel.offset_top = banner_bottom - note_h
	_turn_note_panel.reset_size()


## A short note for a request the screen cannot answer yet (shown in the dark-lacquer brass pill above Z5).
func _toast_or_note(text: String) -> void:
	_set_turn_note(text)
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
		var l10n_cfg: Dictionary = (
			gd.file("l10n_config")
			if (gd != null and gd.registry != null and gd.registry.has_file("l10n_config"))
			else {}
		)
		loc = Loc.new(l10n_cfg, null, Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	HudReadouts.set_active_loc(loc)
	_win.set_loc(loc)
	_full.set_loc(loc)
	for lc in [
		_menu,
		_tips,
		_toast_stack,
		_alert_row,
		_hint_banner,
		_centre,
		_places,
		_map,
		_outliner,
		_comparison,
		_fight,
		_panel,
		_mat_picker,
		_perk_picker,
		_way_glimpse_modal,
		turn
	]:
		if lc != null:
			lc.set("loc", loc)
	for w_init in [
		_win,
		_full,
		_menu,
		_hint_banner,
		_places,
		_outliner,
		_comparison,
		_panel,
		_fight,
		_centre,
		_map,
		_perk_picker,
		_way_glimpse_modal,
		_mat_picker
	]:
		if w_init != null and w_init.has_method("refresh_locale"):
			w_init.call("refresh_locale")
	if _a11y_live_region == null:
		_a11y_live_region = _W.make_live_label(self, "A11yLiveRegion", AccessibilityServer.LIVE_POLITE)
		_a11y_live_region.focus_mode = Control.FOCUS_NONE
		_a11y_live_region.position = Vector2(-10000.0, -10000.0)
		_a11y_live_region.custom_minimum_size = Vector2(1.0, 1.0)
	_refresh_greybox_note()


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
		if _job_busy():
			_on_setting_change_rejected("locale", target_locale, _t("err.busy.season_resolving"))
			return
		if target_locale != _loc().active_locale():
			_loc().set_locale(target_locale)
		return
	_apply_settings()


func _show_dev_hud() -> bool:
	return (
		_args.has("--show-dev-hud")
		or OS.get_cmdline_args().has("--show-dev-hud")
		or OS.get_environment("DEV_HUD") == "1"
	)


## Refreshes the developer `GreyboxNote` tag text and visibility for the active locale.
func _refresh_greybox_note() -> void:
	var note: Label = get_node_or_null("GreyboxNote") as Label
	if note == null or not is_instance_valid(note):
		return
	note.text = _t("ui.map.dev_ratings_off") if _ratings_off() else ""
	note.visible = _show_dev_hud() and (_full == null or not _full.visible) and note.text != ""


func _mode_tip_text(mode_name: String) -> String:
	match mode_name:
		"Terrain":
			return _t("ui.map.mode_tip.terrain")
		"War":
			return _tf("ui.map.mode_tip.diplo_war", "Diplomatic / War lens: highlights active sect wars and territory control.")
		"Auctions":
			return _tf("ui.map.mode_tip.market_auctions", "Market / Auctions lens: highlights open or announced auctions and trade hubs.")
		"Qi & Danger":
			return _tf("ui.map.mode_tip.qi_danger", "Qi Density / Danger lens: shows ambient Qi richness, danger tiers, and active Beast Tides.")
		"Development":
			return _t("ui.map.mode_tip.development")
		"Goods":
			return _t("ui.map.mode_tip.goods")
	return _t("ui.map.not_in_greybox")


func _zoom_ctrl_tip_text(kind: String) -> String:
	return _t(
		(
			"ui.map.zoom_out_or_the_wheel"
			if kind == "out"
			else ("ui.map.zoom_in_or_the_wheel" if kind == "in" else "ui.map.the_whole_continent_0")
		)
	)


## Updates Z1 resource box names, Z2 window buttons, Z4/Z5 labels for the active locale.
func _sync_hud_chrome_locale() -> void:
	_refresh_greybox_note()
	for pair in [
		[_stones, "stones"],
		[_box_life, "lifespan"],
		[_box_cult, "cultivation"],
		[_box_power, "power"],
		[_box_renown, "renown"],
		[_box_sect, "sect"]
	]:
		(pair[0] as ResourceBox).set_resource_name(_t("ui.hud.box." + pair[1]))
	for pair in [
		[_wiki_button, "ui.map.wiki", "ui.map.wiki_f1_terms_traits_realms_elements_ties"],
		[_menu_button, "ui.map.game_menu", "ui.map.game_menu_esc_save_load_settings_quit"]
	]:
		if pair[0] != null and is_instance_valid(pair[0]):
			(pair[0] as Button).accessibility_name = _t(pair[1])
			TooltipLayer.set_tip(pair[0], _t(pair[2]))
	TooltipLayer.set_tip(_portrait, _t("ui.map.your_character_click_to_open_the_sheet_c"))
	TooltipLayer.set_tip(_focus, _t("ui.map.season_focus_opens_the_focus_comparison"))
	_borders_button.text = _t("ui.map.borders")
	_borders_button.accessibility_name = _t(
		"ui.map.borders_on" if _borders_button.button_pressed else "ui.map.borders_off"
	)
	TooltipLayer.set_tip(_borders_button, _t("ui.map.region_and_province_borders_on_the_map_a_set"))
	_names_button.text = _t("ui.map.names")
	TooltipLayer.set_tip(_names_button, _t("ui.map.show_every_village_s_name_on_the_map_off_a_v"))
	_zoom_button.text = _t("ui.map.continent_view" if _map.is_region_zoom() else "ui.map.region_view")
	TooltipLayer.set_tip(_zoom_button, _t("ui.map.zoom_in_around_you_to_see_what_you_can_do_ne"))
	for pair in _zoom_ctrl_tips:
		var zb: Button = pair[0] as Button
		if zb != null and is_instance_valid(zb):
			var z_tip: String = _zoom_ctrl_tip_text(str(pair[1]))
			zb.accessibility_name = z_tip
			TooltipLayer.set_tip(zb, z_tip)
	for pair in _mode_btn_tips:
		if pair[0] != null and is_instance_valid(pair[0]):
			TooltipLayer.set_tip(pair[0], _mode_tip_text(str(pair[1])))
	for mk in _mode_buttons:
		var mb: Button = _mode_buttons[mk] as Button
		if mb != null and is_instance_valid(mb):
			mb.text = _mode_button_label(str(mk), str(_mode_btn_raw.get(mk, mk)))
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
	if _z2_outliner_btn != null and is_instance_valid(_z2_outliner_btn):
		var out_lbl: String = _t("ui.outliner.outliner")
		_z2_outliner_btn.accessibility_name = out_lbl
		TooltipLayer.set_tip(_z2_outliner_btn, out_lbl)
	if _multi_intervention_view_btn != null and is_instance_valid(_multi_intervention_view_btn):
		_multi_intervention_view_btn.text = _tf("ui.seclusion.action_view", "View")
		TooltipLayer.set_tip(
			_multi_intervention_view_btn,
			_tf("ui.seclusion.action_view_tip", "Inspect the event or condition that paused seclusion.")
		)
	if _multi_intervention_meditate_btn != null and is_instance_valid(_multi_intervention_meditate_btn):
		_multi_intervention_meditate_btn.text = _tf("ui.seclusion.action_meditate_now", "Meditate Now (Tĩnh Tâm)")
		TooltipLayer.set_tip(
			_multi_intervention_meditate_btn,
			_tf(
				"ui.seclusion.action_meditate_now_tip",
				"Spend 1 season in Tĩnh Tâm Điều Tức to quiet your Heart Demon (+0 Tu Vi)."
			)
		)
	if _multi_intervention_end_btn != null and is_instance_valid(_multi_intervention_end_btn):
		_multi_intervention_end_btn.text = _tf("ui.seclusion.action_end_retreat", "End Retreat")
		TooltipLayer.set_tip(_multi_intervention_end_btn, _t("ui.map.end_this_multi_season_run_now_and_view_the_s"))
	if _multi_intervention_continue_btn != null and is_instance_valid(_multi_intervention_continue_btn):
		_multi_intervention_continue_btn.text = _tf("ui.seclusion.action_continue_anyway", "Continue Anyway")
		TooltipLayer.set_tip(_multi_intervention_continue_btn, _t("ui.map.advance_or_resume_the_active_multi_season_se"))
	if _multi_strip != null and is_instance_valid(_multi_strip) and _multi_strip.visible:
		_refresh_multi_strip()
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		var clock: Dictionary = GameQuery.clock(session)
		_season.text = _t(
			"ui.map.year", {"p0": _loc().fmt.season_name(int(clock.get("season", 0))), "p1": int(clock.year)}
		)
		_cartouche.custom_minimum_size.x = maxf(160.0, _season.get_minimum_size().x + 74.0)
		if turn != null:
			_refresh_focus()
			_refresh_turn_button()


func _refresh_locale_if_hidden(lc: Control) -> void:
	if lc != null and is_instance_valid(lc) and not lc.visible and lc.has_method(&"refresh_locale"):
		lc.call(&"refresh_locale")


## Live locale switch handler (design/gdd/localization.md Rule 8, AC-L10N-12, < 50 ms):
## refreshes all mounted HUD, windows, tooltips, open blocking cards, caches, and LlmService
## with 0 WorldDB writes, 0 session.rng draws, and 0 onboarding hint_shown increments.
func _on_locale_changed(new_locale: String) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	TranslationServer.set_locale("en" if new_locale == Loc.PSEUDO_LOCALE else new_locale)
	WikiData.clear_cache()
	if _llm != null:
		_llm.sync_language(new_locale)
	_sync_hud_chrome_locale()
	var live_s: bool = session != null and not _busy() and not GameQuery.player(session).is_empty()
	_refresh_gp_alerts_locale()
	if live_s:
		var snap: Dictionary = StateSnapshot.take(session)
		_refresh_boxes(snap)
		if _full != null and _full.visible:
			_sync_full_header_resources(snap, GameQuery.clock(session))
		if not _gp_session_alerts.is_empty():
			_refresh_guidance_hud(snap, true)
		else:
			_alert_row.refresh_locale()
			_refresh_onboarding_hint(true)
		_hint_banner.refresh_locale()
		_toast_stack.refresh_locale()
	else:
		_alert_row.refresh_locale()
		_hint_banner.refresh_locale()
		_toast_stack.refresh_locale()
	_map.refresh_locale()
	if _active_map_mode != "" and live_s:
		_set_province_mode(_active_map_mode)
	elif _active_map_mode != "":
		_update_mode_legend(_active_map_mode)
	if live_s and _outliner.is_open() and _pins != null and not _pins.pins(_world_key()).is_empty():
		_refresh_outliner()
	else:
		_outliner.refresh_locale()
		_refresh_first_steps_card()
	_refresh_gp_banner_locale()
	if _win.visible:
		_in_locale_refresh = true
		_win.refresh_locale()
		_in_locale_refresh = false
	else:
		_refresh_locale_if_hidden.call_deferred(_win)
	for lc in [_places, _panel, _comparison, _full, _fight, _centre, _music_player]:
		if lc.visible:
			lc.refresh_locale()
		else:
			_refresh_locale_if_hidden.call_deferred(lc)
	if live_s and _comparison != null and _comparison.visible:
		_attach_closed_door_duration_picker()
	if _tips.is_open():
		_tips.refresh_locale()
	_position_music_player.call_deferred()
	# CentreWindow.refresh_locale rebuilds the choice cards, which drops the guidance badges and the
	# talisman / prep bars attached by this screen: re-apply them for an open (non-mercy) event.
	if live_s and _centre.visible and _centre.showing_event and not _centre.showing_mercy and session.has_pending_event():
		_apply_guidance_event_card(_current_event_view, _current_event_odds)
		_attach_event_talisman_bar(_current_event_view, GameQuery.talisman_pouch(session))
		_centre.refresh_focus_trap()
		_centre.queue_fit_height()
	if _win.visible and _win.current_kind() == "news":
		_attach_news_gp_links.call_deferred()
	if _places.visible:
		_rebuild_places()
	if _centre.visible and not _centre.showing_event and not _season_gp_events.is_empty():
		_attach_summary_gp_links(_season_gp_events)
	if _way_glimpse_modal != null and _way_glimpse_modal.visible:
		_way_glimpse_modal.refresh_locale()
	if _perk_picker != null and _perk_picker.visible:
		var fresh_perk_view: Dictionary = _build_pending_perk_view(false) if live_s else {}
		_perk_picker.refresh_locale(fresh_perk_view)
	if _mat_picker != null and _mat_picker.visible and _mat_picker.has_method("refresh_locale"):
		_mat_picker.call("refresh_locale")
	if _menu != null:
		if _menu.visible:
			if not _menu.saves.is_empty():
				_menu.saves = localize_save_rows(_menu.saves, _loc())
			if live_s:
				_sync_menu_session_header()
			_menu.refresh_locale()
		else:
			_refresh_locale_if_hidden.call_deferred(_menu)
	if new_locale != _last_announced_locale:
		_last_announced_locale = new_locale
		_announce_polite(
			_t(
				"a11y.locale_switched",
				{"locale_name": str(_loc().fmt.current_profile(new_locale).get("native_name", new_locale))}
			)
		)
	_last_locale_switch_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	_close_context_menu()


func _sync_menu_session_header() -> void:
	var clock: Dictionary = GameQuery.clock(session)
	var season_lbl: String = _loc().fmt.season_name(int(clock.get("season", 0)))
	_menu.seed_text = str(GameQuery.world_seed(session))
	_menu.footer_text = _t("ui.map.world_seed_year", {"p0": _menu.seed_text, "p1": season_lbl, "p2": int(clock.year)})
	_menu.default_name = "%s, %s %d" % [str(GameQuery.player(session).get("name", "")), season_lbl, int(clock.year)]


## Applies every player setting at once (game-menu.md: a change applies the moment it is made).
func _apply_settings() -> void:
	if _settings == null:
		return
	_audio.apply_settings(_settings)
	var mode_changed: bool = _apply_display_settings()
	if _arg_value("--ui-scale", "") == "":
		_ui_scale_pct = int(float(_settings.value("ui_scale")))
	_apply_scale()
	if mode_changed:
		_apply_scale.call_deferred()
	var tips: Dictionary = _cfg.get("tooltips", {}).duplicate(true)
	for tk in ["tooltip_delay", "tooltip_lock_delay", "tooltip_close_grace"]:
		tips[tk] = float(_settings.value(tk))
	var modes: Array = []
	for pair in [["lock_timer", "timer"], ["lock_middle", "middle"], ["lock_click", "click"]]:
		if bool(_settings.value(pair[0])):
			modes.append(pair[1])
	tips["tooltip_lock"] = modes
	_tips.configure(tips)
	var borders: bool = bool(_settings.value("borders"))
	_map.set_borders(borders)
	_borders_button.set_pressed_no_signal(borders)
	_borders_button.accessibility_name = _t("ui.map.borders_on" if borders else "ui.map.borders_off")
	if _fight != null and _fight.has_method("set_show_formation_diagram"):
		_fight.call(
			"set_show_formation_diagram",
			not _args.has("--no-formation-diagram") and bool(_settings.value("fight_formation_diagram"))
		)
	if _fight != null and _fight.has_method("set_settings"):
		_fight.call("set_settings", _settings)
	if _arg_value("--shots", "") == "":
		_apply_accessibility(
			bool(_settings.value("reduced_motion")),
			_args.has("--cb") or str(_settings.value("colourblind")) == "red_green"
		)
	var sfmt: String = _stone_format()
	for sw in [_market_win, _barter_win, _auction_screen]:
		if sw != null and is_instance_valid(sw):
			sw.apply_stone_format(sfmt)
	if session != null and not _busy() and not GameQuery.player(session).is_empty():
		_refresh_boxes(StateSnapshot.take(session))
		_refresh_onboarding_hint()
		if _win.visible and _win.current_kind() in ["market", "inventory", "barter"]:
			_win.refresh()


func _stone_format() -> String:
	return "graded" if (_settings != null and str(_settings.value("spirit_stone_format")) == "graded") else "plain"


func _on_window_setting_changed(key: String, val: Variant) -> void:
	if _settings != null:
		_settings.set_value(key, val)


## Resolves a persisted `window_mode` setting (`"fullscreen"`, `"borderless"`, `"windowed"`) to a
## `DisplayServer.WindowMode` (or `-1` when window mode changes must be skipped in headless/test runs).
static func resolve_window_mode(setting_val: String, cli_args: PackedStringArray, skip_display: bool) -> int:
	if skip_display:
		return -1
	if cli_args.has("--windowed"):
		return DisplayServer.WINDOW_MODE_WINDOWED
	match setting_val.strip_edges().to_lower():
		"windowed":
			return DisplayServer.WINDOW_MODE_WINDOWED
		"borderless":
			return DisplayServer.WINDOW_MODE_MAXIMIZED
		_:
			return DisplayServer.WINDOW_MODE_FULLSCREEN


## Applies persisted `window_mode` and `vsync` settings (strictly skipped in headless / test runs; `MP-20`).
## Returns `true` when the OS window mode changed (caller should re-apply HiDPI scale on the next tick).
func _apply_display_settings() -> bool:
	if _settings == null:
		return false
	var skip_display: bool = (
		DisplayServer.get_name() == "headless"
		or OS.has_feature("headless")
		or _is_test_run()
		or _arg_value("--shots", "") != ""
	)
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(_args)
	var mode_str: String = str(_settings.value("window_mode"))
	var target_mode: int = resolve_window_mode(mode_str, all_args, skip_display)
	var mode_changed: bool = false
	if target_mode >= 0:
		var is_borderless: bool = mode_str.strip_edges().to_lower() == "borderless" and not all_args.has("--windowed")
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, is_borderless)
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)
			mode_changed = true
	if not skip_display:
		var vsync_v: Variant = _settings.value("vsync")
		var vsync_on: bool = vsync_v is bool and (vsync_v as bool)
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
		)
	return mode_changed


## Propagates reduced-motion and colourblind mode to UiSymbols, MapView, FightScreen, TooltipLayer, and all windows (`MP-20`).
func _apply_accessibility(reduced_motion: bool, colourblind: bool) -> void:
	UiSymbols.set_colourblind(colourblind)
	_map.set_accessibility(reduced_motion, colourblind)
	if _tips != null and is_instance_valid(_tips):
		_tips.colourblind = colourblind
		if "reduced_motion" in _tips:
			_tips.set("reduced_motion", reduced_motion)
	if _fight != null and _fight.has_method("set_colourblind"):
		_fight.call("set_colourblind", colourblind)
	if _fight != null and _fight.has_method("set_reduced_motion"):
		_fight.call("set_reduced_motion", reduced_motion)
	if _abode_screen != null and is_instance_valid(_abode_screen):
		if _abode_screen.has_method("set_reduced_motion"):
			_abode_screen.call("set_reduced_motion", reduced_motion)
		else:
			_abode_screen.set("reduced_motion", reduced_motion)
		if "colourblind" in _abode_screen:
			_abode_screen.set("colourblind", colourblind)
	if _tribulation_screen != null and is_instance_valid(_tribulation_screen):
		if _tribulation_screen.has_method("set_reduced_motion"):
			_tribulation_screen.call("set_reduced_motion", reduced_motion)
		else:
			_tribulation_screen.set("reduced_motion", reduced_motion)
		if "colourblind" in _tribulation_screen:
			_tribulation_screen.set("colourblind", colourblind)
	if _refining_screen != null and is_instance_valid(_refining_screen):
		if _refining_screen.has_method("set_accessibility"):
			_refining_screen.call("set_accessibility", reduced_motion, colourblind)
		else:
			_refining_screen.set("reduced_motion", reduced_motion)
			_refining_screen.set("colourblind", colourblind)
	if _talisman_screen != null and is_instance_valid(_talisman_screen):
		if _talisman_screen.has_method("set_accessibility"):
			_talisman_screen.call("set_accessibility", reduced_motion, colourblind)
		else:
			_talisman_screen.set("reduced_motion", reduced_motion)
			_talisman_screen.set("colourblind", colourblind)
	var char_win: GameWindow = _win.window("character") if _win != null else null
	if char_win != null and is_instance_valid(char_win):
		if char_win.has_method("set_reduced_motion"):
			char_win.call("set_reduced_motion", reduced_motion)
		else:
			char_win.set("reduced_motion", reduced_motion)
		if "colourblind" in char_win:
			char_win.set("colourblind", colourblind)
	for aw in [_beasts_win, _market_win, _barter_win, _auction_screen, _mat_picker]:
		if aw != null and is_instance_valid(aw):
			aw.set("reduced_motion", reduced_motion)
			aw.set("colourblind", colourblind)
	for rm_node in [
		_win,
		_full,
		_centre,
		_menu,
		_succession_screen,
		_perk_picker,
		_way_glimpse_modal,
		_win.window("sect") if _win != null else null,
		_win.window("relationships") if _win != null else null,
	]:
		if rm_node != null and is_instance_valid(rm_node):
			rm_node.set("reduced_motion", reduced_motion)
			if rm_node.has_method("set_colourblind"):
				rm_node.call("set_colourblind", colourblind)
			elif "colourblind" in rm_node:
				rm_node.set("colourblind", colourblind)
	if _win != null:
		for wk in ["inventory", "provinces", "quests", "news", "economy", "codex", "rankings", "wiki"]:
			var zw: GameWindow = _win.window(wk)
			if zw != null and is_instance_valid(zw):
				if "reduced_motion" in zw:
					zw.set("reduced_motion", reduced_motion)
				if zw.has_method("set_colourblind"):
					zw.call("set_colourblind", colourblind)
				elif "colourblind" in zw:
					zw.set("colourblind", colourblind)
	if _dao_do_screen != null and is_instance_valid(_dao_do_screen):
		_dao_do_screen.set_accessibility(reduced_motion, colourblind)
	if _panel != null and is_instance_valid(_panel) and _panel.has_method("set_colourblind"):
		_panel.call("set_colourblind", colourblind)
	if _toast_stack != null:
		_toast_stack.reduced_motion_override = reduced_motion
		_toast_stack.colourblind = colourblind
	if _alert_row != null:
		_alert_row.reduced_motion_override = reduced_motion
		_alert_row.set_colourblind(colourblind)
	if _hint_banner != null:
		_hint_banner.reduced_motion_override = reduced_motion
		_hint_banner.colourblind = colourblind
	_refresh_first_steps_card()
	if (_active_map_mode == "goods" or MapView.is_strategic_lens(_active_map_mode)) and session != null:
		_set_province_mode(_active_map_mode)
	if session != null and not _busy():
		if _win != null and _win.visible:
			_win.refresh()
		if _full != null and _full.visible:
			_full.refresh()
	_map.queue_redraw()


## Opens the game menu at [param page]; [param settings_only] in a fight (hud.md Esc rules).
func _open_menu(page: String, opener: Control, settings_only: bool = false) -> void:
	if session == null:
		return
	if _job.is_running() and page != "settings":
		_toast_or_note(_t("err.busy.season_resolving"))
		return
	_close_context_menu()
	_tips.close_all()
	_menu.footer_text = ""
	_menu.seed_text = ""
	_menu.read_only_ended = false
	if not _busy():
		_sync_menu_session_header()
		_menu.read_only_ended = _is_ended_playthrough()
	_menu.saves = _save_rows()
	_menu.open_menu(page, opener if opener != null else _end_turn, settings_only)
	_update_hint_banner_visibility()


func _on_menu_visibility() -> void:
	_menu_dim.visible = _menu.visible
	_sync_toast_deferral()
	_position_alert_row()
	_update_hint_banner_visibility()
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()
	_audio.play_ui("window_open" if _menu.visible else "window_close")
	_sync_music_context()
	if not _menu.visible and session == null and not _job_busy():
		_reopen_title_if_sessionless.call_deferred()


func _on_menu_wiki() -> void:
	_menu.close_menu()
	_open_wiki("")


func _saves_dir() -> String:
	return _SaveCoord.saves_dir(_wcfg, _is_test_run())


func _current_world_versions() -> Dictionary:
	return _SaveCoord.current_world_versions(gd)


static func _file_size_bytes(abs_path: String) -> int:
	return _SaveCoord.file_size_bytes(abs_path)


## Pure off-thread-safe save-row builder (ADR-0011 §6.3): delegates to `_SaveCoord.build_save_rows`.
static func build_save_rows(saves_dir: String, versions: Dictionary) -> Array:
	return _SaveCoord.build_save_rows(saves_dir, versions)


## Main-thread post-pass resolving pure l10n keys returned by [method build_save_rows] via injected [Loc].
static func localize_save_rows(rows: Array, loc_service: Loc) -> Array:
	return _SaveCoord.localize_save_rows(rows, loc_service)


func _save_rows() -> Array:
	return localize_save_rows(build_save_rows(_saves_dir(), _current_world_versions()), _loc())


## Deletes save [param slot] via `SaveStore.delete()` and removes its paired `meta/<slot>.json` sidecar (ADR-0011 §6.2, AC-SL-29).
static func delete_save_slot(saves_dir: String, slot: String) -> int:
	return _SaveCoord.delete_save_slot(saves_dir, slot)


func _on_delete_requested(slot: String) -> void:
	if _job_busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	var err: int = delete_save_slot(_saves_dir(), slot)
	var rows: Array = _save_rows()
	_menu.saves = rows
	var latest: Dictionary = {}
	for raw_r in rows:
		if raw_r is Dictionary and bool((raw_r as Dictionary).get("ok", true)):
			latest = raw_r as Dictionary
			break
	_menu.set_title_latest_save(not latest.is_empty(), latest)
	_menu.set_busy(
		false,
		(
			_t("ui.map.deleted_save", {"p0": slot})
			if err == OK
			else _t("ui.map.could_not_delete_save_error", {"p0": slot, "p1": err})
		)
	)


func _snapshot_frontend_block(world_key: String) -> Dictionary:
	var pins_arr: Array = (
		Array(_pins.to_save(world_key).get("outliner_pins", [])).duplicate(true)
		if (_pins != null and world_key != "")
		else []
	)
	return {
		"outliner_pins": pins_arr,
		"focus_baselines": _focus_baselines.duplicate(true),
		"once_per_bottleneck": _once_per_bottleneck,
		"once_per_lifespan": _once_per_lifespan,
		"first_steps_dismissed": _first_steps_dismissed,
		"first_steps_done": _first_steps_done.duplicate(true),
	}


## Validates all ADR-0007 `"frontend"` keys independently with per-field typed guards
## (including persisted First Steps completion/dismissal state, `T1-01`).
static func parse_frontend_block(block: Variant) -> Dictionary:
	var parsed: Dictionary = _SaveCoord.parse_frontend_block(block)
	parsed["first_steps_dismissed"] = false
	parsed["first_steps_done"] = {}
	if block is Dictionary:
		var d: Dictionary = block as Dictionary
		if d.get("first_steps_dismissed", null) is bool:
			parsed["first_steps_dismissed"] = bool(d["first_steps_dismissed"])
		var raw_fs: Variant = d.get("first_steps_done", null)
		if raw_fs is Dictionary:
			var clean_fs: Dictionary = {}
			for k in raw_fs as Dictionary:
				if k is String and (raw_fs as Dictionary)[k] is bool:
					clean_fs[str(k)] = bool((raw_fs as Dictionary)[k])
			parsed["first_steps_done"] = clean_fs
	return parsed


func _restore_frontend_block(world_key: String, block: Variant) -> void:
	var parsed: Dictionary = parse_frontend_block(block)
	if bool(parsed.get("has_pins", false)) and _pins != null and world_key != "":
		_pins.from_save(world_key, {"outliner_pins": parsed["outliner_pins"]})
	_focus_baselines = Dictionary(parsed.get("focus_baselines", {})).duplicate(true)
	_once_per_bottleneck = bool(parsed.get("once_per_bottleneck", false))
	_once_per_lifespan = bool(parsed.get("once_per_lifespan", false))
	_first_steps_dismissed = bool(parsed.get("first_steps_dismissed", false))
	_first_steps_done = Dictionary(parsed.get("first_steps_done", {})).duplicate(true)
	_refresh_first_steps_card()


func _clear_frontend_life_flags() -> void:
	_focus_baselines = {}
	_once_per_bottleneck = false
	_once_per_lifespan = false
	_snoozed_alert_ids = {}
	_ignored_alert_seasons = {}
	_hint_shown_keys = {}
	_multi_active = false
	_multi_paused = false
	_multi_user_paused = false
	_multi_stop_latched = false
	_multi_wake_detail.clear()
	_multi_auto_countdown = -1.0
	_sealing_auto_countdown = -1.0
	_cancel_prep_odds_debounce()
	_prep_toggle_queue.clear()
	_fight_prep_edits_in_flight = false
	_sync_fight_prep_pending_edits()
	_brew_batch_preflight_approved = false
	_ascension_climax_music_active = false
	_last_travel_preview_key = ""
	_pending_prep_choice_index = -1
	_pending_confirmed_prep_choice = -1
	_pending_prep_action.clear()
	_pending_confirmed_prep_action.clear()
	_pending_fight_prep_cancel.clear()
	_pending_post_clear_reopen_event = false
	_pending_post_clear_action.clear()
	_prep_action_last_odds.clear()
	_preflight_on_cancel = Callable()
	_pending_post_fight_choice.clear()
	_pending_post_fight_quest.clear()
	_pending_post_fight_interact.clear()
	_talk_verb = ""
	_pending_birth_chronicle.clear()
	_wiki_suspended_full = false
	_was_tips_open_for_hint = false
	_last_abode_hint_section = ""
	_closed_door_until_bottleneck = false
	_draft_closed_door_years = 1
	_draft_until_bottleneck = false
	_first_steps_dismissed = false
	_first_steps_done.clear()
	_event_preview_override = {}
	_event_preview_event_key = ""
	_gp_session_alerts.clear()
	_active_fight_winner = ""
	_fight_result_sfx_played = false
	_last_music_sect_key = ""
	_last_music_sect_at_war = false
	_last_music_in_calamity = false
	if _alert_row != null:
		_alert_row.reset_seen_alerts()
	_gp_prev_by_place.clear()
	_gp_seen_event_ids.clear()
	_news_seen_ids.clear()
	_news_seen_world_key = ""
	_news_unread_count = 0
	_sync_news_unread_badge_visual()
	_season_gp_events.clear()
	_gp_banner_queue.clear()
	_gp_banner_active = {}
	_gp_banner_elapsed = 0.0
	_gp_banner_hovered = false
	_outliner_portrait_cache.clear()
	if _gp_banner != null and is_instance_valid(_gp_banner):
		_gp_banner.visible = false


## Picks the next rotating autosave slot in `autosave_1..autosave_<ring_size>` (ADR-0011 §6.1, AC-SL-29).
static func next_autosave_slot(saves_dir: String, ring_size: int, last_index: int = 0) -> Dictionary:
	return _SaveCoord.next_autosave_slot(saves_dir, ring_size, last_index)


## Auto-disambiguates [param raw_name] against [param existing_slots] case-insensitively (ADR-0011 §6.4).
static func disambiguate_slot(
	raw_name: String, existing_slots: PackedStringArray, max_bytes: int = TextNorm.DEFAULT_SLOT_MAX_BYTES
) -> String:
	return _SaveCoord.disambiguate_slot(raw_name, existing_slots, max_bytes)


func _autosave_interval() -> int:
	return maxi(0, int(_wcfg.get("saves", {}).get("autosave_interval_seasons", 4)))


func _autosave_ring_size() -> int:
	return maxi(1, int(_wcfg.get("saves", {}).get("autosave_slots", 3)))


func _autosave_on_quit_enabled() -> bool:
	return bool(_wcfg.get("saves", {}).get("autosave_on_quit", true))


func _maybe_periodic_autosave() -> void:
	if _is_test_run() or session == null or _busy() or _is_ended_playthrough() or _autosave_interval() <= 0:
		return
	_autosave_seasons_since += 1
	if _autosave_seasons_since >= _autosave_interval():
		_autosave_seasons_since = 0
		_start_rolling_autosave(false)


func _start_rolling_autosave(quit_after: bool = false) -> bool:
	if session == null or _busy() or _is_ended_playthrough():
		return false
	var pick: Dictionary = next_autosave_slot(_saves_dir(), _autosave_ring_size(), _autosave_last_index)
	_autosave_last_index = int(pick.index)
	var clock: Dictionary = GameQuery.clock(session)
	var me: Dictionary = GameQuery.player(session)
	var display_name: String = (
		"Autosave %d — %s, %s %d"
		% [_autosave_last_index, str(me.get("name", "")), str(clock.season_name), int(clock.year)]
	)
	if quit_after:
		_quit_after_save = true
		_quit_mode = "autosave_and_quit"
		if _menu.visible:
			_menu.set_busy(true, _t("ui.map.autosaving"))
	_dispatch_save_job(display_name, str(pick.slot), true)
	return true


func _dispatch_save_job(display_name: String, slot: String, is_autosave: bool, is_quicksave: bool = false) -> void:
	var req: Dictionary = _SaveCoord.build_save_request(
		session,
		_saves_dir(),
		slot,
		display_name,
		is_autosave,
		_snapshot_frontend_block(_world_key()),
		_current_world_versions()
	)
	_save_target = {"name": display_name, "slot": slot, "autosave": is_autosave, "quicksave": is_quicksave}
	_job_kind = "save"
	_job.start(_save_game_job.bind(req))


## Pure policy guard for F9 Quick-Load: strictly disabled in One Life (Ironman) mode (W2-15).
static func can_quickload_mode(mode: String) -> bool:
	return mode.strip_edges().to_lower() == KarmicRules.MODE_CONTINUE


## True when the currently shown full screen is a locked flow where F1/F5/F9 must not interrupt (FP-18 / FP-34).
func _is_in_locked_full_screen() -> bool:
	if _full == null or not _full.visible or _full.is_exiting():
		return false
	var cur: GameWindow = _full.current()
	return (cur is AuctionHouse) or (cur == _tribulation_screen) or (cur == _succession_screen)


func _can_quick_save_load(allow_in_full: bool) -> bool:
	if _is_any_modal_open():
		return false
	if not allow_in_full:
		return _is_map_clear_for_hotkeys()
	if _is_in_locked_full_screen():
		return false
	return not (
		(_debug_console != null and _debug_console.is_open())
		or (_menu != null and _menu.visible)
		or (_fight != null and _fight.visible)
		or (_centre != null and _centre.visible)
		or (_comparison != null and _comparison.visible)
		or (_win != null and _win.visible and not _win.is_exiting())
		or (_panel != null and _panel.visible)
		or (_places != null and _places.visible)
		or (_people_list != null and _people_list.visible)
		or (_context_menu != null and _context_menu.is_open())
		or (_mat_picker != null and _mat_picker.visible)
		or (_perk_picker != null and _perk_picker.visible)
		or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		or (_z7_modal_holder != null and (_z7_modal_holder.visible or _z7_modal_holder.get_child_count() > 0))
		or (_profile_notice_panel != null and is_instance_valid(_profile_notice_panel) and _profile_notice_panel.visible)
	)


## Quick-saves the active session into the dedicated `"quicksave"` slot when idle on the clear map or safe full-screen (W2-15 / FP-34).
func _try_quicksave(allow_in_full: bool = false) -> bool:
	if session == null or _busy() or _is_ended_playthrough() or not _can_quick_save_load(allow_in_full):
		return false
	var clock: Dictionary = GameQuery.clock(session)
	var me: Dictionary = GameQuery.player(session)
	var me_nm: String = str(me.get("name", "")).strip_edges()
	var s_nm: String = str(clock.get("season_name", "")).strip_edges()
	var yr: int = int(clock.get("year", 0))
	var display_name: String = (
		"Quicksave — %s, %s %d" % [me_nm, s_nm, yr]
		if (me_nm != "" and s_nm != "")
		else "Quicksave"
	)
	_dispatch_save_job(display_name, "quicksave", false, true)
	return true


## Quick-loads the `"quicksave"` slot when idle on the clear map or safe full-screen; strictly blocked in One Life / Ironman mode (W2-15 / FP-34).
func _try_quickload(allow_in_full: bool = false) -> bool:
	if session == null or _busy() or not _can_quick_save_load(allow_in_full):
		return false
	var pmeta: Dictionary = GameQuery.playthrough_meta(session)
	var mode: String = str(pmeta.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE))
	if not can_quickload_mode(mode):
		if _audio != null:
			_audio.play_ui("refusal")
		_toast_or_note(_t("ui.map.quickload_blocked_ironman"))
		return false
	var store := SaveStore.new(_saves_dir())
	if not store.list_slots().has("quicksave"):
		if _audio != null:
			_audio.play_ui("refusal")
		_toast_or_note(_t("ui.map.quickload_none"))
		return false
	_on_load_requested("quicksave")
	return true


func _save_game_job(req: Dictionary) -> Dictionary:
	return _SaveCoord.execute_save_job(session, req)


func _on_save_requested(name: String, slot: String) -> void:
	if _busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	if _is_ended_playthrough():
		_menu.show_status(_t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
		return
	_menu.set_busy(true, _t("ui.map.saving"))
	_dispatch_save_job(name, slot, false)


## Pure decision helper for Save & Quit / Autosave & Quit completion:
## fails closed so quitting proceeds ONLY when quit was armed and the primary save succeeded (`ok == true` and `err == OK`).
static func _should_quit_after_save(res: Dictionary, is_quit_armed: bool) -> bool:
	if not is_quit_armed:
		return false
	var has_ok: bool = res.has("ok")
	var has_err: bool = res.has("err")
	if not has_ok and not has_err:
		return false
	if has_ok and not bool(res.get("ok", false)):
		return false
	if has_err and int(res.get("err", ERR_INVALID_DATA)) != OK:
		return false
	return true


func _on_save_done(out: Dictionary) -> void:
	var err: int = int(out.get("err", ERR_INVALID_DATA))
	var save_ok: bool = _should_quit_after_save(out, true)
	var meta_err: int = int(out.get("meta_err", OK))
	var slot: String = str(out.get("slot", _save_target.get("slot", "save")))
	var display_name: String = str(out.get("name", _save_target.get("name", slot)))
	var is_autosave: bool = bool(out.get("autosave", _save_target.get("autosave", false)))
	var is_quicksave: bool = bool(_save_target.get("quicksave", false))
	_menu.saves = (
		localize_save_rows(Array(out.get("rows", [])), _loc())
		if (out.has("rows") and out.get("rows") is Array)
		else _save_rows()
	)
	var err_code: int = err if err != OK else ERR_INVALID_DATA
	var msg: String = (
		_t(
			"ui.map.saved_as_file_json_but_save_details_could_no" if meta_err != OK else "ui.map.saved_as_file_json",
			{"p0": display_name, "p1": slot}
		)
		if save_ok
		else (
			_t("ui.map.autosave_failed_error", {"p0": err_code})
			if is_autosave
			else _t("ui.map.the_save_failed_error_is_the_disk_full", {"p0": err_code})
		)
	)
	_audio.play_ui("save_ok" if save_ok else "refusal")
	_save_target = {}
	if is_quicksave and not _menu.visible:
		_menu.set_busy(false, "" if (save_ok and meta_err == OK) else msg)
		if save_ok and meta_err == OK:
			_toast_or_note(_t("ui.map.quicksave_ok", {"p0": display_name}))
		else:
			_toast_or_note(msg)
			if _toast_stack != null:
				_toast_stack.push_toast({"text": msg, "kind": "warning"})
	elif is_autosave and not _menu.visible:
		_menu.set_busy(false, "" if (save_ok and meta_err == OK) else msg)
		if not save_ok or meta_err != OK:
			_toast_or_note(msg)
			if _toast_stack != null:
				_toast_stack.push_toast({"text": msg, "kind": "warning"})
	else:
		_menu.set_busy(false, msg)
		if not save_ok and not _menu.visible:
			_toast_or_note(msg)
			if _toast_stack != null:
				_toast_stack.push_toast({"text": msg, "kind": "warning"})
	if _quit_after_save:
		var was_quit_armed: bool = _quit_after_save
		_quit_after_save = false
		_quit_mode = ""
		if _should_quit_after_save(out, was_quit_armed):
			var tree: SceneTree = get_tree()
			if tree != null:
				tree.quit()
		else:
			_quitting_in_progress = false


func _shutdown_session_async(old: GameSession) -> void:
	if old == null:
		return
	var job := BackgroundCall.new()
	job.start(
		func() -> bool:
			old.shutdown()
			return true
	)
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
		if str(existing.get("id", "")) != "":
			seen_season[str(existing["id"])] = true
	for item in raw as Array:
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


func _open_fight_screen(fight_dto: Dictionary, situation: String, auto_play: Variant = null) -> void:
	_active_fight_winner = str(fight_dto.get("winner", "")).strip_edges().to_upper()
	_fight_result_sfx_played = false
	_fight.open_fight(fight_dto, situation, auto_play)
	if _audio != null:
		_audio.play_sfx("combat_start")
	_sync_music_context()


## FP-06: plays the win/loss sting on the verdict beat (FightScreen.fight_verdict_shown, emitted once per fight when
## its result banner appears), guarded so the window-close path can never double it. [param won] is FightScreen's
## view (winner == "A"); the recorded fight winner wins when known, so a draw stays silent.
func _on_fight_verdict_shown(won: bool) -> void:
	if _fight_result_sfx_played:
		return
	_fight_result_sfx_played = true
	var w: String = _active_fight_winner
	_active_fight_winner = ""
	if _audio == null:
		return
	if w == "A" or (w == "" and won):
		_audio.play_sfx("combat_win")
	elif w == "B":
		_audio.play_sfx("combat_loss")
	_refresh_onboarding_hint()


func _on_alert_row_warning_appeared(_alert_ids: Array[String]) -> void:
	if _audio != null and _alert_row != null and _alert_row.has_alerts():
		_audio.play_ui("alert_warn")


func _is_reduced_motion_now() -> bool:
	return (_settings != null and bool(_settings.value("reduced_motion"))) or InputGuards.should_reduce_animation()


## Plays the Golden Dao-Lotus celebration burst over the Map HUD on realm breakthroughs (`T1-03`).
func _trigger_map_breakthrough_vfx() -> void:
	if not is_inside_tree():
		return
	NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.50, 0.34),
		Color(0.98, 0.82, 0.30, 1.0),
		NonCombatVfxFx.TEX_LOTUS_BLOOM,
		_is_reduced_motion_now(),
		"NonCombatVfxMapBreakthrough",
		true
	)


## Triggers celebratory audio and NonCombatVfxFx bursts for minor-stage advances, Sect Head Accession,
## Formal Adoption, and Đạo Đồ Subtree Respec (`T1-03`, `T1-05`).
func _maybe_trigger_milestone_payoffs(
	done_action: String, result: Dictionary, vfx_host_override: Control = null, audio_already_routed: bool = true
) -> void:
	var ok_r: bool = bool(result.get("ok", false))
	var events: Array = Array(result.get("events", []))
	if events.any(func(e): return e is Dictionary and str((e as Dictionary).get("kind", "")) == "life_ended"):
		return
	var rm: bool = _is_reduced_motion_now()
	var host: Control = vfx_host_override if vfx_host_override != null else (self if is_inside_tree() else null)
	var win_host: Control = (
		vfx_host_override
		if vfx_host_override != null
		else (
			_win.current()
			if (
				_win != null
				and is_instance_valid(_win)
				and _win.visible
				and not _win.is_exiting()
				and _win.current() != null
				and is_instance_valid(_win.current())
			)
			else host
		)
	)
	var has_minor_stage: bool = false
	var has_head_accession: bool = (
		ok_r
		and (
			done_action == "claim_sect_head_succession"
			or (done_action == "challenge_for_sect_head" and bool(result.get("promoted", false)))
		)
	)
	var has_adoption: bool = ok_r and done_action == "adopt_disciple_as_child"
	var has_respec: bool = ok_r and done_action == "respec_subtree"
	for raw_e in events:
		if not (raw_e is Dictionary):
			continue
		var ek: String = str((raw_e as Dictionary).get("kind", "")).strip_edges().to_lower()
		if ek == "minor_stage_up":
			has_minor_stage = true
		elif ek == "sect_head_accession":
			has_head_accession = true
		elif ek == "formal_adoption":
			has_adoption = true
	if has_minor_stage:
		# Guard minor-stage chime so end_season / window actions whose AudioCueRouter.on_action_result already played
		# sfx_daodo_notable_unlock never double-fire; play only on multi_run or unrouted callers (Swarm P1-12).
		if (done_action == "multi_run" or not audio_already_routed) and _audio != null and _audio.cues != null:
			_audio.cues.play_minor_stage_up()
		if host != null:
			NonCombatVfxFx.play_minor_stage_up_burst(host, rm)
	if has_head_accession and win_host != null:
		NonCombatVfxFx.play_sect_head_accession_burst(win_host, rm)
	if has_adoption and win_host != null:
		NonCombatVfxFx.play_formal_adoption_burst(win_host, rm)
	if has_respec and host != null:
		var host_respec: Control = (
			vfx_host_override
			if vfx_host_override != null
			else (
				_dao_do_screen
				if (_dao_do_screen != null and is_instance_valid(_dao_do_screen) and _full != null and _full.visible and _full.current() == _dao_do_screen)
				else host
			)
		)
		NonCombatVfxFx.play_subtree_respec_burst(host_respec, rm)


func _maybe_trigger_breakthrough_stinger(done_action: String, result: Dictionary) -> void:
	if _audio == null:
		return
	var ok_r: bool = bool(result.get("ok", false))
	var events: Array = Array(result.get("events", []))
	if events.any(func(e): return e is Dictionary and str((e as Dictionary).get("kind", "")) == "life_ended"):
		return
	if done_action == "breakthrough" and ok_r and bool(result.get("success", false)):
		_audio.trigger_breakthrough_stinger()
		_trigger_map_breakthrough_vfx()
		return
	for raw_e in events:
		if not (raw_e is Dictionary):
			continue
		var ev: Dictionary = raw_e as Dictionary
		if str(ev.get("kind", "")).strip_edges().to_lower() == "breakthrough":
			var passed: bool = bool(ev.get("success", ev.get("ok", ev.get("passed", false))))
			if passed:
				_audio.trigger_breakthrough_stinger()
				_trigger_map_breakthrough_vfx()
				return


func _sync_music_context() -> void:
	if _audio == null:
		return
	var full_open: bool = _full != null and _full.visible and not _full.is_exiting()
	var win_open: bool = _win != null and _win.visible and not _win.is_exiting()
	var cur_full: GameWindow = _full.current() if full_open else null
	var in_fight: bool = _fight != null and _fight.visible and not _fight.is_fight_prep_open()
	var fight_is_trib: bool = (
		in_fight
		and (
			(_fight.has_method("is_tribulation_fight") and bool(_fight.call("is_tribulation_fight")))
			or (_fight.has_method("_is_tribulation_fight") and bool(_fight.call("_is_tribulation_fight")))
		)
	)
	var in_trib: bool = (
		(full_open and _tribulation_screen != null and (cur_full == _tribulation_screen or _tribulation_screen.visible))
		or fight_is_trib
	)
	# FP-05: once a survived tribulation's final outcome is on screen the storm is over: drop in_tribulation and
	# play the post-storm calm (event_special/after_the_tribulation_rain) with the normal ambience bed.
	var trib_calm: bool = (
		in_trib
		and not fight_is_trib
		and not in_fight
		and _tribulation_screen.has_method(&"is_survived_final_shown")
		and bool(_tribulation_screen.call(&"is_survived_final_shown"))
	)
	if trib_calm:
		in_trib = false
	var trib_calm_started: bool = trib_calm and not _trib_calm_music_active
	_trib_calm_music_active = trib_calm
	var in_succession: bool = (
		full_open
		and _succession_screen != null
		and (cur_full == _succession_screen or _succession_screen.visible)
	)
	var succession_started: bool = in_succession and not _succession_music_active
	_succession_music_active = in_succession
	var has_session_now: bool = session != null and not _busy() and not GameQuery.player(session).is_empty()
	var on_title_screen: bool = (
		session == null
		or (
			_menu != null
			and _menu.visible
			and _menu.has_method("is_title_screen")
			and bool(_menu.call("is_title_screen"))
		)
	)
	var in_pause_menu: bool = session != null and not on_title_screen and _menu != null and _menu.visible
	var sect_key: String = _last_music_sect_key
	var sect_at_war: bool = _last_music_sect_at_war
	var in_calamity: bool = _last_music_in_calamity
	if has_session_now:
		sect_key = ""
		sect_at_war = false
		var sv: Dictionary = GameQuery.sect(session)
		if not sv.is_empty():
			if sv.get("sect", null) is Dictionary:
				sect_key = str((sv["sect"] as Dictionary).get("key", ""))
			if bool(sv.get("at_war", false)):
				sect_at_war = true
		in_calamity = GameQuery.in_calamity(session)
		_last_music_sect_key = sect_key
		_last_music_sect_at_war = sect_at_war
		_last_music_in_calamity = in_calamity
	var at_war: bool = in_fight or sect_at_war
	# FP-46: gently duck ambience & music by -4 dB when the Pause Menu is open over gameplay (restored on close).
	_audio.set_ambience_duck_db(-6.0 if in_fight else (-4.0 if in_pause_menu else 0.0))
	if _audio.music != null and _audio.music.has_method(&"set_pause_duck_db"):
		_audio.music.call(&"set_pause_duck_db", -4.0 if in_pause_menu else 0.0)
	# FP-46: route indoor sanctuary & workshop views (Abode, Refining, Talismans) to abode_sanctum,
	# and trade views (Market, Barter, Auction) to market_auction.
	var in_abode: bool = (
		full_open
		and (
			(_abode_screen != null and (cur_full == _abode_screen or _abode_screen.visible))
			or (_refining_screen != null and (cur_full == _refining_screen or _refining_screen.visible))
			or (_talisman_screen != null and (cur_full == _talisman_screen or _talisman_screen.visible))
		)
	)
	var in_auction: bool = (
		full_open
		and _auction_screen != null
		and (cur_full == _auction_screen or _auction_screen.visible)
	)
	var cur_win_kind: String = _win.current_kind() if win_open else ""
	var in_market: bool = (
		win_open
		and (
			cur_win_kind in ["market", "barter"]
			or (_market_win != null and _win.current() == _market_win)
			or (_barter_win != null and _win.current() == _barter_win)
		)
	)
	var amb_ctx: Dictionary = {
		"on_title_screen": on_title_screen,
		"in_tribulation": in_trib,
		"in_abode": in_abode,
		"in_market_auction": in_auction or in_market,
	}
	if has_session_now:
		amb_ctx["season"] = _season_shot if _season_shot >= 0 else int(GameQuery.clock(session).get("season", -1))
		var here_d: Dictionary = GameQuery.here(session)
		if not here_d.is_empty():
			amb_ctx["region_name"] = str(here_d.get("region_name", ""))
			amb_ctx["place_name"] = str(here_d.get("name", ""))
			var tile_raw: Variant = here_d.get("tile", [])
			if tile_raw is Array and (tile_raw as Array).size() >= 2:
				var tile_arr: Array = tile_raw as Array
				var land_d: Dictionary = GameQuery.tile_land_details(
					session, int(tile_arr[0]), int(tile_arr[1]), _continent_grid
				)
				if not land_d.is_empty():
					if land_d.has("temp_c"):
						amb_ctx["temp_c"] = float(land_d.get("temp_c", 15.0))
					var art_c: Dictionary = (
						land_d.get("art_context", {}) as Dictionary
						if (land_d.get("art_context", null) is Dictionary)
						else {}
					)
					amb_ctx["climate_band"] = str(art_c.get("climate_band", land_d.get("climate_band", "")))
					amb_ctx["biome"] = str(art_c.get("biome", land_d.get("biome", "")))
	_audio.set_ambience(AudioCueRouter.resolve_ambience_pool(amb_ctx))
	# FP-05, FP-46, FP-65, FP-74 & T1-03: prefer bespoke Succession elegy on death SuccessionScreen,
	# `ascension_beyond_mortal_dust` for Lv 110 Ascension climax & ascended ending screen, and reflective
	# post-tribulation calm track (`after_the_tribulation_rain`) on survived Heavenly Tribulation.
	var is_ascended_now: bool = _is_ascended_playthrough()
	var is_ascended_succ: bool = in_succession and is_ascended_now
	var is_ended_ascended: bool = not in_succession and _is_ended_playthrough() and is_ascended_now
	var is_ascension_climax: bool = (
		full_open
		and _tribulation_screen != null
		and (cur_full == _tribulation_screen or _tribulation_screen.visible)
		and _tribulation_screen.has_method(&"active_mode")
		and str(_tribulation_screen.call(&"active_mode")) == TribulationScreen.MODE_ASCENSION
	)
	var ascension_climax_started: bool = is_ascension_climax and not _ascension_climax_music_active
	_ascension_climax_music_active = is_ascension_climax
	var ended_ascended_started: bool = is_ended_ascended and not _ascended_end_music_active
	_ascended_end_music_active = is_ended_ascended
	var use_ascension_theme: bool = is_ascension_climax or is_ascended_succ or is_ended_ascended or (trib_calm and is_ascended_now)
	var special_track_id: String = (
		ASCENSION_THEME_TRACK_ID
		if use_ascension_theme
		else (SUCCESSION_ELEGY_TRACK_ID if in_succession else TRIB_CALM_TRACK_ID)
	)
	if trib_calm_started or succession_started or ended_ascended_started or ascension_climax_started:
		_prefer_music_track(special_track_id)
	var special_active: bool = trib_calm or in_succession or is_ended_ascended or is_ascension_climax
	var music_ctx: Dictionary = {
		"in_menu": on_title_screen and not in_fight and not in_trib,
		"special_event": special_active,
		"in_tribulation": in_trib and not is_ascension_climax,
		"in_calamity": in_calamity and not in_fight,
		"at_war": at_war,
		"in_fight": in_fight,
		"sect_key": sect_key
	}
	if special_active:
		music_ctx["preferred_track_id"] = special_track_id
	_audio.update_music_context(music_ctx)


## FP-05: the event_special track authored for the calm after a survived Heavenly Tribulation (audio_config.json).
const TRIB_CALM_TRACK_ID := "after_the_tribulation_rain"
## FP-65: bespoke melancholic guqin + xiao elegy authored for death SuccessionScreen (audio_config.json).
const SUCCESSION_ELEGY_TRACK_ID := "elegy_of_passing_seasons"
## T1-03: triumphant Lv 110 Ascension climax & ending screen track (audio_config.json).
const ASCENSION_THEME_TRACK_ID := "ascension_beyond_mortal_dust"


## Queues [param track_id] as the music director's next pick BEFORE the context change that switches pools, so the
## move is one smooth crossfade onto that track (FP-05). Uses MusicDirector.prefer_next_track when present.
func _prefer_music_track(track_id: String) -> void:
	if _audio == null or _audio.music == null:
		return
	if _audio.music.has_method(&"prefer_next_track"):
		_audio.music.call(&"prefer_next_track", track_id)
	elif "_preferred_next_track_id" in _audio.music:
		_audio.music.set(&"_preferred_next_track_id", track_id)


func _on_music_track_started(_track: Dictionary) -> void:
	# Track title and pool feedback live exclusively in the Z1 MusicPlayerWidget and its tooltip;
	# never push automatic BGM or scored Succession/Tribulation track changes into ToastStack.
	pass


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


func _sync_toast_deferral() -> void:
	if _toast_stack != null:
		_toast_stack.set_deferred_mode(
			(
				(_fight != null and _fight.visible)
				or (_full != null and _full.visible and _full.current() == _tribulation_screen)
				or (_menu != null and _menu.visible)
			)
		)
	if is_inside_tree():
		_layout_bottom_toolbar()
		_layout_bottom_toolbar.call_deferred()


func _on_load_requested(slot: String) -> void:
	if _job_busy():
		_menu.show_status(_t("err.busy.season_resolving"))
		return
	_menu.set_busy(true, _t("ui.map.loading"))
	_job_kind = "load"
	_job.start(_load_game.bind(slot, _loc().active_locale()))


## Off the main thread (a job): reads save [param slot] into a new session. {ok, lines, session}.
func _load_game(slot: String, locale_code: String = "") -> Dictionary:
	var d: Variant = SaveStore.new(_saves_dir()).read(slot)
	if not (d is Dictionary):
		return {"ok": false, "error_key": "ui.map.cannot_read_this_file", "lines": []}
	var llm := _make_llm(locale_code)
	var s := GameSession.new(gd, llm, null, _codex_store, _achievement_store)
	var r: Dictionary = s.load_dict(d, true)
	var ok: bool = bool(r.get("ok", false))
	return {
		"ok": ok,
		"lines": Array(r.get("lines", [])),
		"newly_earned_achievements": Array(r.get("newly_earned_achievements", [])),
		"session": s if ok else null,
		"llm": llm if ok else null,
		"frontend": d.get("frontend", null)
	}


func _swap_session(out: Dictionary, restore_frontend: bool) -> void:
	var old: GameSession = session
	session = out.session
	_session_shut_down = false
	_hud_tip_cache_rev = -1
	_hud_portrait_realm_index = -2
	_hud_portrait_src = null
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
	_dao_do_screen.way_effect_not_run = GameQuery.way_effect_not_run_map(session)
	if restore_frontend:
		_restore_frontend_block(_world_key(), out.get("frontend", null))
	_win.reset_session()
	_panel.close_panel()
	_places.close_panel()
	_full.reset_session()
	_perk_picker.close_picker()
	_way_glimpse_modal.close_modal()
	_toast_stack.clear_all()
	if _continent_grid == null and gd != null:
		var g_now := ContinentGrid.from_continent(gd)
		if g_now.errors.is_empty():
			_continent_grid = g_now
			_update_map_safe_margins()
			_map.setup(g_now, _greybox(), float(_bubble_cfg().get("region_zoom", 4.0)))
	_z1.visible = true
	_sync_succession_chrome(false)
	_set_zones_shown(true)
	_menu.set_busy(false, "")
	_menu.close_menu()
	_rebuild_places()
	_refresh()


func _on_load_done(out: Dictionary) -> void:
	if not bool(out.get("ok", false)) or out.get("session") == null:
		var err_key: String = str(out.get("error_key", ""))
		var raw_lines: Array = Array(out.get("lines", [])) if out.get("lines") is Array else []
		var joined: String = " ".join(raw_lines).strip_edges()
		var err_msg: String = (
			_t(err_key)
			if err_key != ""
			else (joined if joined != "" else _t("ui.map.the_save_could_not_be_loaded"))
		)
		_menu.set_busy(false, err_msg)
		if not _menu.visible:
			_toast_or_note(err_msg)
			if _toast_stack != null:
				_toast_stack.push_toast({"text": err_msg, "kind": "warning"})
		else:
			_audio.play_ui("refusal")
		return
	_swap_session(out, true)
	consume_newly_earned_achievements(out)
	if _needs_succession():
		_open_full("succession")
		return
	if _is_ended_playthrough():
		var ended_lines: Array = (
			[_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo_2")] + Array(out.get("lines", []))
		)
		_centre_summary(_t("ui.map.this_life_has_ended"), _append_season_achievement_echo(ended_lines))
		return
	var blk_k: String = str(session.pending_blocker().get("kind", "none"))
	if (
		(blk_k == "perk_pick" and _open_perk_picker_if_pending(true))
		or (blk_k == "way_glimpse" and _open_way_glimpse_if_pending(true))
	):
		return
	_centre_summary(_t("ui.map.game_loaded"), _append_season_achievement_echo(Array(out.get("lines", []))))


func _on_new_game_requested(spec: Dictionary) -> void:
	if _job_busy():
		_menu.show_status(_t("ui.map.not_while_a_job_is_running"))
		return
	var seed_v: int = int(spec.get("seed", int(Time.get_unix_time_from_system()) % 1000000007))
	_menu.set_busy(true, _t("ui.map.generating_the_world"))
	_job_kind = "start_new_game"
	_job.start(_new_game_with_spec.bind(seed_v, spec, _loc().active_locale()))


func _on_start_new_game_done(out: Dictionary) -> void:
	if not bool(out.get("ok", false)) or out.get("session") == null:
		_menu.set_busy(false, _t("ui.map.could_not_start_a_new_game"))
		return
	_swap_session(out, false)
	var ng_res: Dictionary = Dictionary(out.get("result", {}))
	consume_newly_earned_achievements(ng_res)
	var ng_lines: Array = Array(ng_res.get("lines", [])).duplicate()
	if _open_perk_picker_if_pending(false):
		# FP-17: cache arrival chronicle lines so they prepend to the post-perk summary instead of being discarded.
		_pending_birth_chronicle = ng_lines
		return
	_centre_summary(_t("ui.map.a_new_life"), _append_season_achievement_echo(ng_lines))


func _build_pending_perk_view(resumed: bool) -> Dictionary:
	var blk: Dictionary = session.pending_blocker()
	if str(blk.get("kind", "none")) != "perk_pick":
		return {}
	var sv: Dictionary = GameQuery.succession_view(session)
	var offer_ids: Array = Array(sv.get("pending_perk_offer", []))
	if offer_ids.is_empty():
		return {}
	var cv: Dictionary = GameQuery.character(session, "")
	var cf: Dictionary = Dictionary(cv.get("fate", {}))
	var pinfo := {
		"name": str(cv.get("name", "")),
		"realm_label": str(cv.get("realm_label", "")),
		"origin": str(cf.get("origin", "")),
		"roots": Dictionary(cv.get("roots", {})).duplicate(true),
		"talents": Array(cv.get("talents", [])).duplicate(true),
		"held_perks": Array(cf.get("perks", [])).duplicate(true)
	}
	return _PerkPickerOverlay.build_offer_view(
		gd,
		offer_ids,
		str(blk.get("title", "birth")),
		str(cf.get("birth_mode", sv.get("birth_mode", "thien_dinh"))),
		resumed,
		pinfo,
		_loc()
	)


## Inspects `session.pending_blocker()` and pure-peek `GameQuery.succession_view(session)` /
## `GameQuery.character(session, "")`; opens `_perk_picker` when a Birth or Succession Destiny Perk
## offer is waiting (with [param resumed] = true showing the reload-safe resume banner).
func _open_perk_picker_if_pending(resumed: bool = false) -> bool:
	if session == null or _busy():
		return false
	var pview: Dictionary = _build_pending_perk_view(resumed)
	if Array(pview.get("perks", [])).is_empty():
		return false
	_close_context_menu()
	_tips.close_all()
	_centre.hide_window()
	turn.window_open = true
	_perk_picker.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
	_perk_picker.open_picker(pview, _end_turn)
	_process_dim()
	_update_hint_banner_visibility()
	return true


func _commit_z7_blocker(modal: Control, busy_key: String, job_kind: String, act: Callable) -> void:
	if _busy() or session == null:
		return
	_tips.close_all()
	modal.call("set_busy", true, _t(busy_key))
	_job_kind = job_kind
	turn.resolving = true
	_process_dim()
	_job.start(func() -> Dictionary: return session.run(act))


func _finish_z7_blocker(
	modal: Control, close_fn: String, result: Dictionary, fail_key: String, title_txt: String
) -> void:
	turn.resolving = false
	if not bool(result.get("ok", false)):
		modal.call("set_busy", false, "")
		modal.call("show_error", " ".join(Array(result.get("lines", [_t(fail_key)])).map(func(x): return str(x))))
		_refresh()
		_process_dim()
		return
	modal.call(close_fn)
	turn.window_open = _centre.visible
	_process_dim()
	consume_newly_earned_achievements(result)
	_rebuild_places()
	_refresh()
	_win.refresh()
	_full.refresh()
	_centre_summary(title_txt, _append_season_achievement_echo(Array(result.get("lines", []))))


func _on_perk_confirmed(perk_id: String) -> void:
	_commit_z7_blocker(_perk_picker, "ui.map.locking_in_destiny_perk", "commit_perk", session.commit_perk.bind(perk_id))


func _on_commit_perk_done(result: Dictionary) -> void:
	var merged_result: Dictionary = result
	var summary_title: String = _t("ui.map.destiny_perk_chosen")
	if bool(result.get("ok", false)) and not _pending_birth_chronicle.is_empty():
		# FP-17: prepend the cached birth arrival chronicle before the Destiny Perk confirmation lines.
		merged_result = result.duplicate(true)
		var combined_lines: Array = _pending_birth_chronicle.duplicate()
		combined_lines.append_array(Array(result.get("lines", [])))
		merged_result["lines"] = combined_lines
		_pending_birth_chronicle.clear()
		summary_title = _t("ui.map.a_new_life")
	_finish_z7_blocker(
		_perk_picker, "close_picker", merged_result, "ui.map.could_not_apply_destiny_perk", summary_title
	)
	if bool(result.get("ok", false)) and _audio != null:
		_audio.play_sfx("sfx_daodo_keystone_awaken")  # FP-21a: the Destiny Perk lock-in is a milestone beat
	if bool(result.get("ok", false)) and _centre != null and _centre.visible:
		var rm: bool = bool(_settings.value("reduced_motion")) if _settings != null else false
		NonCombatVfxFx.play_destiny_perk_burst(_centre, rm)


func _way_effect_rules_map() -> Dictionary:
	var out: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file("combat_effects"):
		return out
	var ef_map: Variant = gd.file("combat_effects").get("effects", {})
	if ef_map is Dictionary:
		for ek in ef_map as Dictionary:
			var ev: Variant = (ef_map as Dictionary)[ek]
			if ev is Dictionary and str((ev as Dictionary).get("rule", "")) != "":
				out[str(ek)] = str((ev as Dictionary)["rule"])
	return out


func _open_way_glimpse_if_pending(resumed: bool = false) -> bool:
	if session == null or _busy() or str(session.pending_blocker().get("kind", "none")) != "way_glimpse":
		return false
	var wdata: Dictionary = GameQuery.dao_ways(session)
	if Array(Dictionary(wdata.get("pending_way_glimpse", {})).get("offer_cards", [])).is_empty():
		return false
	var cv: Dictionary = GameQuery.character(session, "")
	var nr_map: Dictionary = GameQuery.way_effect_not_run_map(session)
	var gview: Dictionary = _WayGlimpseModal.build_view(
		wdata,
		_way_effect_rules_map(),
		{"name": str(cv.get("name", "")), "realm_label": str(cv.get("realm_label", "")), "resumed": resumed},
		nr_map
	)
	_close_context_menu()
	_tips.close_all()
	_centre.hide_window()
	turn.window_open = true
	_way_glimpse_modal.effect_not_run = nr_map
	_way_glimpse_modal.reduced_motion = bool(_settings.value("reduced_motion")) if _settings != null else false
	_way_glimpse_modal.open_modal(gview, _end_turn)
	_process_dim()
	_update_hint_banner_visibility()
	return true


func _on_way_glimpse_chosen(way_id: String) -> void:
	_commit_z7_blocker(
		_way_glimpse_modal, "ui.way.glimpse.committing", "way_pick_glimpse", session.way_pick_glimpse.bind(way_id)
	)


func _on_way_glimpse_requested(focus_category: String = "") -> void:
	if _busy() or session == null:
		return
	_on_window_action("dao_do", "glimpse_dao_way", [focus_category, ""])


func _on_way_glimpse_reroll_requested(focus_category: String = "") -> void:
	_commit_z7_blocker(
		_way_glimpse_modal,
		"ui.way.glimpse.rerolling",
		"way_reroll_glimpse",
		session.reroll_dao_way.bind(focus_category)
	)


func _on_way_reroll_glimpse_done(result: Dictionary) -> void:
	turn.resolving = false
	if not bool(result.get("ok", false)):
		_way_glimpse_modal.call("set_busy", false, "")
		_way_glimpse_modal.call(
			"show_error",
			" ".join(Array(result.get("lines", [_t("ui.way.glimpse.commit_failed")])).map(func(x): return str(x)))
		)
		_process_dim()
		return
	var wdata: Dictionary = GameQuery.dao_ways(session)
	var cv: Dictionary = GameQuery.character(session, "")
	var nr_map: Dictionary = GameQuery.way_effect_not_run_map(session)
	var gview: Dictionary = _WayGlimpseModal.build_view(
		wdata,
		_way_effect_rules_map(),
		{"name": str(cv.get("name", "")), "realm_label": str(cv.get("realm_label", "")), "resumed": false},
		nr_map
	)
	_way_glimpse_modal.effect_not_run = nr_map
	if _way_glimpse_modal.has_method("refresh_view"):
		_way_glimpse_modal.call("refresh_view", gview)
	else:
		_way_glimpse_modal.open_modal(gview, _end_turn)
	_process_dim()


func _on_way_pick_glimpse_done(result: Dictionary) -> void:
	_finish_z7_blocker(
		_way_glimpse_modal,
		"close_modal",
		result,
		"ui.way.glimpse.commit_failed",
		_t("ui.way.glimpse.declined_title" if bool(result.get("declined", false)) else "ui.way.glimpse.chosen_title")
	)
	if bool(result.get("ok", false)) and not bool(result.get("declined", false)) and _audio != null:
		_audio.play_sfx("sfx_way_unlock_guqin")  # FP-21a: unlocking a Dao Way via Way Glimpse
	if (
		bool(result.get("ok", false))
		and not bool(result.get("declined", false))
		and _centre != null
		and _centre.visible
	):
		var rm: bool = bool(_settings.value("reduced_motion")) if _settings != null else false
		NonCombatVfxFx.play_way_unlock_burst(_centre, rm)


func _on_quit_requested(save_first: bool) -> void:
	if save_first:
		if _busy():
			_menu.show_status(_t("err.busy.season_resolving"))
			return
		if _is_ended_playthrough():
			_menu.show_status(_t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
			return
		_quit_after_save = true
		_quit_mode = "save_and_quit"
		_on_save_requested(
			_menu.default_name, disambiguate_slot(_menu.default_name, SaveStore.new(_saves_dir()).list_slots())
		)
	else:
		if (
			_autosave_on_quit_enabled()
			and not _is_test_run()
			and session != null
			and not _busy()
			and not _is_ended_playthrough()
			and _start_rolling_autosave(true)
		):
			return
		get_tree().quit()


func _input(event: InputEvent) -> void:
	if _debug_console != null and _debug_console.handle_key_event(event):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		return
	# FP-34: Enter confirms active FocusComparison even when an option radio button holds focus
	# (non-option interactive controls and competing modals keep their normal Enter activation).
	if (
		_boot_completed
		and _comparison != null
		and _comparison.visible
		and not (_debug_console != null and _debug_console.is_open())
		and not (_menu != null and _menu.visible)
		and not (_fight != null and _fight.visible)
		and not (_centre != null and _centre.visible)
		and not (_perk_picker != null and _perk_picker.visible)
		and not (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		and not (_mat_picker != null and _mat_picker.visible)
		and not (_z7_modal_holder != null and _z7_modal_holder.visible)
		and not (
			_profile_notice_panel != null
			and is_instance_valid(_profile_notice_panel)
			and _profile_notice_panel.visible
		)
		and event is InputEventKey
	):
		var ke_cmp: InputEventKey = event as InputEventKey
		var k_cmp: Key = ke_cmp.physical_keycode if ke_cmp.physical_keycode != KEY_NONE else ke_cmp.keycode
		if (
			ke_cmp.pressed
			and not ke_cmp.echo
			and not ke_cmp.ctrl_pressed
			and not ke_cmp.alt_pressed
			and not ke_cmp.meta_pressed
			and k_cmp in [KEY_ENTER, KEY_KP_ENTER]
		):
			var vp_cmp: Viewport = get_viewport()
			if vp_cmp == null or not InputGuards.is_text_input_active(vp_cmp):
				var fo_cmp: Control = vp_cmp.gui_get_focus_owner() if vp_cmp != null else null
				var fo_name: String = str(fo_cmp.name) if fo_cmp != null else ""
				var is_option_or_confirm: bool = (
					fo_name == "ConfirmButton" or fo_name.begins_with("OptionSelect_")
				)
				var blocking_focus: bool = (
					(fo_cmp is BaseButton or fo_cmp is OptionButton or fo_cmp is CheckButton)
					and not is_option_or_confirm
				)
				if not blocking_focus and _comparison.selected_id() != "":
					_comparison.confirm()
					if vp_cmp != null:
						vp_cmp.set_input_as_handled()
					return


func _unhandled_input(event: InputEvent) -> void:
	if not _boot_completed:
		return
	if _debug_console != null and _debug_console.is_open():
		return
	if not (event is InputEventJoypadButton) or not event.is_pressed():
		return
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
## "close_hotkey", or "" when ignored).
static func route_full_screen_key(
	ke: InputEventKey,
	owner_ctl: Control,
	tooltip_open: bool,
	letter_hotkeys: bool,
	current_kind: String,
	key_kind: String
) -> String:
	var fk: Key = ke.physical_keycode
	if fk == KEY_ESCAPE:
		return "tooltip" if tooltip_open else "escape"
	if ke.ctrl_pressed and fk == KEY_S:
		return "menu_save"
	if ke.ctrl_pressed and fk == KEY_L:
		return "menu_load"
	if (
		not ke.ctrl_pressed
		and not ke.alt_pressed
		and not InputGuards.is_control_text_input(owner_ctl)
		and letter_hotkeys
		and current_kind != ""
		and key_kind == current_kind
	):
		return "close_hotkey"
	return ""


## Routes F1/F5/F9 shortcuts while FullScreenHost is visible (FP-18 / FP-34).
## Returns "wiki", "quicksave", "quickload", "blocked_locked" (locked full screens consume F1/F5/F9 without firing),
## or "" when modifiers, focused text inputs, or other keys should ignore the shortcut.
static func route_full_screen_shortcut(
	ke: InputEventKey,
	owner_ctl: Control,
	in_locked_full: bool
) -> String:
	if ke == null or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed:
		return ""
	if InputGuards.is_control_text_input(owner_ctl):
		return ""
	var fk: Key = ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
	if fk != KEY_F1 and fk != KEY_F5 and fk != KEY_F9:
		return ""
	if in_locked_full:
		return "blocked_locked"
	if fk == KEY_F1:
		return "wiki"
	if fk == KEY_F5:
		return "quicksave"
	return "quickload"


func _is_map_clear_for_hotkeys() -> bool:
	return not (
		(_debug_console != null and _debug_console.is_open())
		or (_menu != null and _menu.visible)
		or (_fight != null and _fight.visible)
		or (_full != null and _full.visible and not _full.is_exiting())
		or (_centre != null and _centre.visible)
		or (_comparison != null and _comparison.visible)
		or (_win != null and _win.visible and not _win.is_exiting())
		or (_panel != null and _panel.visible)
		or (_places != null and _places.visible)
		or (_people_list != null and _people_list.visible)
		or (_context_menu != null and _context_menu.is_open())
		or (_mat_picker != null and _mat_picker.visible)
		or (_perk_picker != null and _perk_picker.visible)
		or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		or (_z7_modal_holder != null and (_z7_modal_holder.visible or _z7_modal_holder.get_child_count() > 0))
		or (_profile_notice_panel != null and is_instance_valid(_profile_notice_panel) and _profile_notice_panel.visible)
	)


func _unhandled_key_input(event: InputEvent) -> void:
	if not _boot_completed:
		return
	if _debug_console != null and _debug_console.is_open():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	var key: Key = ke.physical_keycode if ke.physical_keycode != KEY_NONE else ke.keycode
	if _menu.visible:
		if key == KEY_ESCAPE:
			_menu.back_or_close()
			get_viewport().set_input_as_handled()
		return
	if _fight.visible:
		return
	if _full != null and _full.visible and not _full.is_exiting():
		var owner_full: Control = get_viewport().gui_get_focus_owner()
		if key == KEY_ESCAPE:
			if _full.current() is _RefiningWindow:
				if (
					(
						(_full.current() as _RefiningWindow).handle_escape_with_tooltips(
							_tips != null and _tips.is_open(), _tips != null and _tips.owns(owner_full)
						)
						== "tooltip"
					)
					and _tips != null
				):
					_tips.close_top()
				get_viewport().set_input_as_handled()
				return
			if _full.current() is _TalismanScreen:
				(_full.current() as _TalismanScreen).handle_escape(_tips)
				get_viewport().set_input_as_handled()
				return
			if _full.current() is DaoDoScreen:
				if _busy():
					_dao_do_screen.show_reply([_t("err.busy.season_resolving")])
				elif InputGuards.is_text_input_active(get_viewport()):
					InputGuards.cancel_text_input(get_viewport())
				elif _tips != null and _tips.is_open():
					_tips.close_top()
				else:
					_full.escape()
				get_viewport().set_input_as_handled()
				return
		var text_active_full: bool = InputGuards.is_text_input_active(get_viewport())
		if text_active_full:
			if key == KEY_ESCAPE:
				InputGuards.cancel_text_input(get_viewport())
				get_viewport().set_input_as_handled()
			if not ke.ctrl_pressed or key == KEY_ESCAPE:
				return
		# FP-18 / FP-34: allow F1 Wiki and F5/F9 Quicksave/Quickload inside safe _full views;
		# block inside locked full screens (Auction, Tribulation, Succession; F9 also respects Ironman guard).
		var full_fn_action: String = route_full_screen_shortcut(ke, owner_full, _is_in_locked_full_screen())
		if full_fn_action != "":
			match full_fn_action:
				"wiki":
					_handle_f1_wiki()
				"quicksave":
					_try_quicksave(true)
				"quickload":
					_try_quickload(true)
			get_viewport().set_input_as_handled()
			return
		match route_full_screen_key(
			ke,
			owner_full,
			_tips != null and _tips.is_open(),
			_letter_hotkeys(),
			_full.current().kind() if _full.current() != null else "",
			_window_for_key(key)
		):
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
	if ke.ctrl_pressed and key in [KEY_S, KEY_L]:
		_open_menu("save" if key == KEY_S else "load", _menu_button)
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F1 and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if not InputGuards.is_text_input_active(get_viewport()):
			_handle_f1_wiki()
			get_viewport().set_input_as_handled()
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner()
	if (
		(_mat_picker != null and _mat_picker.visible)
		or (_perk_picker != null and _perk_picker.visible)
		or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		or (_z7_modal_holder != null and _z7_modal_holder.visible)
	):
		if key == KEY_ESCAPE:
			_on_escape(owner_ctl)
			get_viewport().set_input_as_handled()
		return
	var text_active: bool = InputGuards.is_text_input_active(get_viewport())
	if key == KEY_V and _person_open() and not text_active:
		(_win.current() as CharacterWindow).jump_to_verbs()
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F5 and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if not text_active:
			_try_quicksave()
			get_viewport().set_input_as_handled()
		return
	if key == KEY_F9 and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if not text_active:
			_try_quickload()
			get_viewport().set_input_as_handled()
		return
	if key == KEY_SPACE and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if not text_active and _multi_active and _is_map_clear_for_hotkeys():
			_toggle_multi_stepper_pause()
			get_viewport().set_input_as_handled()
		return
	if key in [KEY_ENTER, KEY_KP_ENTER]:
		if not text_active and _comparison != null and _comparison.visible:
			# FP-34: Enter confirms the active FocusComparison modal cleanly.
			_comparison.confirm()
			get_viewport().set_input_as_handled()
			return
		if not text_active and _is_map_clear_for_hotkeys():
			_try_end_turn()
			get_viewport().set_input_as_handled()
	elif key == KEY_HOME and not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
		if not text_active and _is_map_clear_for_hotkeys():
			recenter_camera_on_player()
			get_viewport().set_input_as_handled()
	elif key in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT, KEY_0, KEY_KP_0]:
		if not text_active:
			var zstep: float = float(_greybox().get("map_zoom", {}).get("zoom_step", 1.25))
			if key in [KEY_0, KEY_KP_0]:
				_map.zoom_fit()
			else:
				_map.zoom_by(zstep if key in [KEY_EQUAL, KEY_KP_ADD] else 1.0 / zstep)
			get_viewport().set_input_as_handled()
	elif key == KEY_ESCAPE:
		_on_escape(owner_ctl)
		get_viewport().set_input_as_handled()
	elif key == KEY_P and not text_active and _letter_hotkeys():
		_toggle_places(_places_button)
		get_viewport().set_input_as_handled()
	elif (
		not text_active
		and not ke.alt_pressed
		and not ke.ctrl_pressed
		and _letter_hotkeys()
		and _window_for_key(key) != ""
	):
		var wk: String = _window_for_key(key)
		_toggle_window(wk, _win_buttons.get(wk, _end_turn))
		get_viewport().set_input_as_handled()


func _on_panel_visibility() -> void:
	if _panel.visible:
		_places.close_panel()
		_win.close_panel()
		_tips.close_all()
	_sync_map_blocked_rects()
	_position_alert_row.call_deferred()
	_update_hint_banner_visibility()
	_sync_music_context()


func _on_escape(owner_ctl: Control) -> void:
	if _context_menu != null and _context_menu.is_open():
		_context_menu.close_menu()
		return
	if _panel != null and _panel.is_lightbox_open():
		_panel.close_lightbox()
		return
	var focus: String = (
		"tooltip"
		if _tips.owns(owner_ctl)
		else (
			"panel"
			if (
				owner_ctl != null
				and (
					_panel == owner_ctl
					or _panel.is_ancestor_of(owner_ctl)
					or _people_list.is_ancestor_of(owner_ctl)
					or _win.owns(owner_ctl)
				)
			)
			else (
				"places"
				if (owner_ctl != null and (_places == owner_ctl or _places.is_ancestor_of(owner_ctl)))
				else ("z7" if (owner_ctl != null and _centre.is_ancestor_of(owner_ctl)) else "")
			)
		)
	)
	var mp_open: bool = _mat_picker != null and _mat_picker.visible
	var z7_open: bool = _z7_modal_holder != null and _z7_modal_holder.visible
	var notice_open: bool = (
		_profile_notice_panel != null and is_instance_valid(_profile_notice_panel) and _profile_notice_panel.visible
	)
	var pp_modal_now: bool = _perk_picker != null and _perk_picker.visible and not _tips.is_open()
	var wg_modal_now: bool = _way_glimpse_modal != null and _way_glimpse_modal.visible and not _tips.is_open()
	match EscRouter.pick(
		{
			"modal_open": _comparison.visible or mp_open or pp_modal_now or wg_modal_now or z7_open or notice_open,
			"focus": focus,
			"tooltip_open": _tips.is_open(),
			"running": _multi_active or _sealing_strip.visible,
			"text_input_active": InputGuards.is_text_input_active(get_viewport()),
			"z7_open": _centre.visible,
			"card_blocking": _centre.visible and _centre.showing_event,
			"panel_open": _panel.visible or _people_list.visible or (_win.visible and not _win.is_exiting()),
			"places_open": _places.visible
		}
	):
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
					_open_menu(
						"menu",
						(
							owner_ctl
							if (owner_ctl != null and _way_glimpse_modal.is_ancestor_of(owner_ctl))
							else _menu_button
						)
					)
			elif pp_modal_now:
				_open_menu(
					"menu",
					owner_ctl if (owner_ctl != null and _perk_picker.is_ancestor_of(owner_ctl)) else _menu_button
				)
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
			if _win.visible and not _win.is_exiting():
				if not (
					_win.current() != null
					and _win.current().has_method("cancel_inline")
					and _win.current().cancel_inline()
				):
					_win.close_panel()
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


# --- Tooltip content (design/ux/hud.md, Tooltips: name, key fact, one-line summary, then the Breakdown) -------------


func _ensure_hud_tip_cache() -> bool:
	if session == null or _busy() or GameQuery.player(session).is_empty():
		return false
	var cached_s: Variant = _hud_tip_cache_session_ref.get_ref() if _hud_tip_cache_session_ref != null else null
	var rev: int = session.get_state_revision()
	if cached_s != session or _hud_tip_cache_rev != rev:
		_hud_tip_cache_session_ref = weakref(session)
		_hud_tip_cache_rev = rev
		_hud_tip_cache_snap = StateSnapshot.take(session)
		_hud_tip_cache_res = GameQuery.resources(session)
		_hud_tip_cache_req = GameQuery.level_requirement(session)
		_hud_tip_cache_rate = GameQuery.breakdown(session, "rate")
		_hud_tip_cache_life = GameQuery.breakdown(session, "lifespan")
		_hud_tip_cache_rebuilds += 1
	return true


func _tip_stones(_at: Vector2) -> Variant:
	if not _ensure_hud_tip_cache():
		return ""  # never read the session while a job runs on it
	return {
		"title": _t("ui.map.spirit_stones_linh_thach"),
		"fact":
		_t("ui.map.held") + " " + HudReadouts.format_stones_tooltip(float(_hud_tip_cache_snap.linh_thach), "", _loc()),
		"summary": _t("ui.map.the_only_money"),
		"body": TooltipLayer.parse_body(_t("ui.map.markets_sect_services_and_teleport_arrays_pr")),
		"wiki": "linh_thach"
	}


func _tip_season(_at: Vector2) -> Variant:
	if _busy() or GameQuery.player(session).is_empty():
		return ""  # never read the session while a job runs on it
	return {
		"title": _season.text,
		"fact": str(GameQuery.clock(session).label),
		"summary": _t("ui.map.the_calendar_one_turn_is_one_season"),
		"body": TooltipLayer.parse_body(_t("ui.map.end_the_turn_to_pass_one_mua_season")),
		"wiki": "mua"
	}


func _tip_cultivation(_at: Vector2) -> Variant:
	if not _ensure_hud_tip_cache():
		return ""  # never read the session while a job runs on it
	var loc_inst: Loc = _loc()
	var snap: Dictionary = _hud_tip_cache_snap
	var rate: Dictionary = _hud_tip_cache_rate
	var rate_step: Dictionary = (
		loc_inst.fmt.format_breakdown_step({"op": "=", "value": float(rate.total), "after": float(rate.total)})
		if loc_inst != null
		else {"value_text": str(rate.total)}
	)
	return {
		"title": _t("ui.hud.tip.cultivation_title", {"realm": str(snap.realm_label)}),
		"fact": HudReadouts.cultivation_text(float(snap.tu_vi), _hud_tip_cache_req),
		"summary": _t("ui.hud.tip.cultivation_summary", {"rate": str(rate_step.get("value_text", "0"))}),
		"body": TooltipLayer.parse_body(_t("ui.hud.tip.cultivation_body")),
		"breakdown": rate,
		"wiki": "tu_vi"
	}


func _tip_lifespan(_at: Vector2) -> Variant:
	if not _ensure_hud_tip_cache():
		return ""  # never read the session while a job runs on it
	var loc_inst: Loc = _loc()
	var snap: Dictionary = _hud_tip_cache_snap
	var life: Dictionary = _hud_tip_cache_life
	var adv_cfg: Dictionary = (
		gd.file("session_advisor")
		if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor"))
		else {}
	)
	var life_sev: String = lifespan_severity_for(float(snap.age), float(life.total), adv_cfg)
	var warn: bool = life_sev != "none"
	var warn_mark: String = " (!!)" if life_sev == "urgent" else (" (!)" if life_sev == "warn" else "")
	return {
		"title": _t("ui.map.lifespan_tho_nguyen"),
		"fact":
		(
			HudReadouts.lifespan_text(float(snap.age), float(life.total), loc_inst)
			+ ((" · " + _t("ui.map.little_lifespan_left") + warn_mark) if warn else "")
		),
		"summary": _t("ui.map.when_age_reaches_lifespan_this_life_ends"),
		"body": TooltipLayer.parse_body(_t("ui.map.every_mua_season_costs_a_quarter_year_of_tho")),
		"breakdown": life,
		"wiki": "tho_nguyen"
	}


func _tip_power(_at: Vector2) -> Variant:
	if not _ensure_hud_tip_cache():
		return ""  # never read the session while a job runs on it
	var res: Dictionary = _hud_tip_cache_res
	if int(res.power) < 0:
		return {"title": _t("ui.hud.box.power"), "summary": _t("ui.map.you_have_no_rating_yet_it_comes_from_rated_f")}
	return {
		"title": _t("ui.hud.box.power"),
		"fact": ("~" if bool(res.provisional) else "") + HudReadouts.stones_text(float(res.power), _loc()),
		"summary":
		(
			_t("ui.map.your_power_number_provisional_until_your_fir")
			if bool(res.provisional)
			else _t("ui.map.your_power_number_from_rated_fights")
		),
		"body": TooltipLayer.parse_body(_t("ui.map.shown_one_season_late_the_rankings_window_is"))
	}


func _tip_renown(_at: Vector2) -> Variant:
	return {
		"title": _t("ui.map.renown_danh_vong"),
		"summary": _t("ui.map.not_tracked_by_the_game_yet"),
		"body": TooltipLayer.parse_body(_t("ui.map.how_widely_your_deeds_are_known_its_sources"))
	}


func _tip_sect(_at: Vector2) -> Variant:
	if not _ensure_hud_tip_cache():
		return ""  # never read the session while a job runs on it
	var res: Dictionary = _hud_tip_cache_res
	return {
		"title": _t("ui.map.sect_contribution_cong_hien"),
		"fact": HudReadouts.stones_text(float(res.contribution), _loc()),
		"summary": _t("ui.map.earned_by_sect_duties_and_missions_buys_rank")
	}


## Routes F1 to the visible onboarding hint's wiki article when active, otherwise opens the Wiki index (FP-18).
func _handle_f1_wiki() -> void:
	var target: String = ""
	if _hint_banner != null and _hint_banner.visible:
		target = _hint_banner.current_wiki_target()
	_open_wiki(target)


## Opens the wiki (design/ux/wiki.md) at [param key] ("" the index; a bare term id from a tooltip is a term entry).
## The tooltip chain closes first once Wiki opens; an open wiki takes the entry as a new history step.
## FP-18: when opened from inside a `_full` workshop, suspends `_full` in place ONLY after Wiki actually opens so a
## blocked job or failed reader can never strand an invisible full-screen workshop.
func _open_wiki(key: String) -> bool:
	var should_suspend_full: bool = _full != null and _full.visible and not _full.is_exiting()
	if not _open_window("wiki", key, "", _end_turn):
		return false
	if _tips != null:
		_tips.close_all()
	if should_suspend_full and _full != null and _full.visible and not _full.is_exiting():
		_wiki_suspended_full = true
		_full.visible = false
		_update_hint_banner_visibility()
		_refresh_onboarding_hint()
		_sync_music_context()
	return true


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
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and _defer_wm_close_to_autosave():
		return
	elif what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if session != null and not _session_shut_down:
			session.cancel_ratings()
		if _job.is_running():
			var finished_out: Variant = _job.finish()
			if finished_out is Dictionary:
				var stray: Variant = (finished_out as Dictionary).get("session", null)
				if stray is GameSession and stray != session:
					(stray as GameSession).shutdown()
		_reap_shutdown_jobs(true)
		if session != null and not _session_shut_down:
			_session_shut_down = true
			session.shutdown()
		if what == NOTIFICATION_PREDELETE:
			_free_unparented_member_nodes()
		elif _wm_close_intercepted and is_inside_tree():
			# auto-accept-quit is off on interactive runs (FP-08): this close must end the app itself.
			_quitting_in_progress = true
			get_tree().quit()


## FP-08: on an interactive run, the first OS close (Alt+F4 / window × / taskbar) with a live, idle, saveable session
## and `autosave_on_quit` on starts the same rolling autosave as the Quit menu; _on_save_done quits when it lands.
## Returns true when the close was handed to that save. A second close while it runs (the re-entrancy guard), or a
## close that cannot save, returns false so the normal teardown runs and quits immediately: it never hangs.
func _defer_wm_close_to_autosave() -> bool:
	if not _wm_close_intercepted or not is_inside_tree() or _quitting_in_progress:
		return false
	_quitting_in_progress = true
	if (
		_autosave_on_quit_enabled()
		and not _is_test_run()
		and session != null
		and not _session_shut_down
		and not _busy()
		and not _is_ended_playthrough()
		and _start_rolling_autosave(true)
	):
		if _menu == null or not _menu.visible:
			_toast_or_note(_t("ui.map.autosaving"))
		return true
	return false


func _free_unparented_member_nodes() -> void:
	for n in [
		_map,
		_context_menu,
		_loading,
		_loading_label,
		_z1,
		_z1_boxes,
		_strip,
		_cartouche,
		_season_icon,
		_alert_row,
		_hint_banner,
		_gp_banner,
		_gp_banner_glyph,
		_gp_banner_label,
		_gp_banner_jump,
		_gp_banner_close,
		_reminder_pip,
		_reminder_pip_lbl,
		_z3,
		_z4,
		_z4_modes_row,
		_z4_controls_row,
		_z5,
		_mode_legend,
		_toast_stack,
		_stones,
		_box_life,
		_box_cult,
		_box_power,
		_box_renown,
		_box_sect,
		_season,
		_focus,
		_zoom_button,
		_comparison,
		_end_turn,
		_turn_note,
		_turn_note_panel,
		_sheet_button,
		_portrait,
		_panel,
		_province,
		_fight,
		_people_list,
		_places,
		_win,
		_menu,
		_audio,
		_music_player,
		_debug_console,
		_full,
		_dao_do_screen,
		_tribulation_screen,
		_succession_screen,
		_refining_screen,
		_talisman_screen,
		_sealing_strip,
		_sealing_label,
		_sealing_bar,
		_sealing_stop_btn,
		_sealing_step_btn,
		_sealing_inspect_btn,
		_sealing_cancel_btn,
		_multi_strip,
		_multi_label,
		_multi_bar,
		_multi_stop_btn,
		_multi_step_btn,
		_multi_end_btn,
		_mat_picker,
		_perk_picker,
		_way_glimpse_modal,
		_menu_dim,
		_borders_button,
		_names_button,
		_outliner,
		_tips,
		_centre,
		_dim,
	]:
		if n != null and is_instance_valid(n) and (n as Node).get_parent() == null:
			(n as Node).free()


# --- Demo run for screenshots ----------------------------------------------------------------------------------------


func _run_demo() -> void:
	var dir: String = _arg_value("--shot-dir", "user://hud-greybox")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var tag: String = "%dx%d" % [get_viewport_rect().size.x, get_viewport_rect().size.y]
	if get_window().content_scale_factor != 1.0:  # a scaled run is named by its window and scale, not its layout size
		tag = (
			"%dx%d-scale%d"
			% [get_window().size.x, get_window().size.y, roundi(get_window().content_scale_factor * 100.0)]
		)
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
		var travel_btn := _panel.find_child("PrimaryActionButton", true, false) as Button
		if travel_btn != null and not travel_btn.disabled:
			travel_btn.pressed.emit()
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
		_check(
			"clicking a place opens Place Details",
			_panel.visible and _panel.mode() == "place"
		)
		await _shot(dir, "12-input-place-clicked", tag)
		var travel_btn := _panel.find_child("PrimaryActionButton", true, false) as Button
		if travel_btn != null:
			await _click(travel_btn.get_global_rect().get_center())
		_check(
			"clicking Travel here opens the focus comparison with Travel preselected",
			_comparison.visible and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + target
		)
		var confirm_btn: Button = null
		for b in _comparison.find_children("*", "Button", true, false):
			if b.text == _t("ui.dao_do.confirm"):
				confirm_btn = b
		if confirm_btn != null:
			await _click(confirm_btn.get_global_rect().get_center())
		_check(
			"confirming in the comparison sets Travel to it",
			turn.focus == TurnController.FOCUS_TRAVEL and turn.destination_id == target and not _comparison.visible
		)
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
	await _seconds(0.6)  # the delay is in seconds (0.3 s); frames run faster than 60 a second here
	_check(
		(
			"hovering the spirit stones opens their tooltip (opened: %s; hovered: %s)"
			% [
				str(_tips.chain.levels[0].content.get("title", "")) if _tips.is_open() else "none",
				(
					str(get_viewport().gui_get_hovered_control().get_path())
					if get_viewport().gui_get_hovered_control() != null
					else "none"
				)
			]
		),
		_tips.is_open() and str(_tips.chain.levels[0].content.get("title", "")).contains("Spirit stones")
	)
	var ws: Array = _tips.words(0)
	if not ws.is_empty():
		await _move((ws[0] as Control).get_global_rect().get_center())
		await _seconds(0.6)  # the delay is in seconds (0.3 s); frames run faster than 60 a second here
		_check(
			(
				"hovering a highlighted word opens a second tooltip (levels %d; %s)"
				% [_tips.chain.levels.size(), _demo_under((ws[0] as Control).get_global_rect().get_center())]
			),
			_tips.chain.levels.size() == 2
		)
		if _tips.view(1) != null:
			await _move(_tips.view(1).get_global_rect().get_center())
			await _frames(3)
			await _mouse_button(_tips.view(1).get_global_rect().get_center(), MOUSE_BUTTON_MIDDLE)
			_check("a middle click locks the chain", _tips.chain.is_locked())
			await _shot(dir, "22-tooltip-nested", tag)
			var away: Vector2 = _map.get_global_rect().get_center() + Vector2(0, 120)
			await _move(away)
			await _seconds(1.0)  # longer than the 0.3 s grace
			_check("a locked chain stays open with the pointer away", _tips.chain.levels.size() == 2)
			await _click(away)
			_check(
				"a click outside closes it and does not reach the map",
				not _tips.is_open() and not _comparison.visible and not _panel.visible
			)
	# Keyboard
	_stones.grab_focus()
	await _frames(2)
	await _key(KEY_Q)
	_check(
		"Q opens the focused readout's tooltip, locked, with focus inside",
		_tips.chain.is_locked() and _tips.owns(get_viewport().gui_get_focus_owner())
	)
	await _key(KEY_ENTER)
	_check(
		"Enter on a highlighted word opens its tooltip with focus in it",
		_tips.chain.levels.size() == 2 and _tips.owns(get_viewport().gui_get_focus_owner())
	)
	for i in 6:
		await _key(KEY_TAB)
	_check(
		"Tab wraps inside the tooltip",
		_tips.view(1) != null and _tips.view(1).is_ancestor_of(get_viewport().gui_get_focus_owner())
	)
	var back_to: Control = _tips.words(0)[0] if not _tips.words(0).is_empty() else null
	await _key(KEY_ESCAPE)
	_check(
		"Esc closes only the top tooltip and focus goes back to its word",
		_tips.chain.levels.size() == 1 and get_viewport().gui_get_focus_owner() == back_to
	)
	await _key(KEY_ESCAPE)
	_check(
		"Esc again closes the root and focus goes back to the source",
		not _tips.is_open() and get_viewport().gui_get_focus_owner() == _stones
	)
	# Depth: Enter down the first words to the 5th level, whose word opens the wiki.
	await _key(KEY_Q)
	for lvl in 4:
		await _key(KEY_ENTER)
	_check("five levels open", _tips.chain.levels.size() == 5)
	await _shot(dir, "23-tooltip-depth-5", tag)
	await _key(KEY_ENTER)
	_check(
		"a word at the 5th level opens the wiki instead of a 6th level",
		_win.visible and _win.current_kind() == "wiki" and not _tips.is_open()
	)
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
	_check(
		"Esc closes the season summary (a waiting event's card shows instead)",
		not _centre.visible or _centre.showing_event
	)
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
	if not at_home:  # the Travel step lands where its row sits on screen, so at some sizes the place is empty
		for pl in GameQuery.known_places(session):
			people = GameQuery.people_at(session, str(pl.id))
			if not people.is_empty():
				break
	var pick: String = ""
	var my_realm: int = int(StateSnapshot.take(session).get("realm_index", 0))
	var best: int = -1
	for x in people.slice(0, 20):  # the opponent whose practice fight shows the most stacks, statuses and steps
		var f: Dictionary = GameQuery.practice_fight(session, str(x.id))
		var score: int = (
			Array(f.get("rows", []))
			. filter(func(r): return str(r.kind) in ["stacks", "status", "step", "feed", "effect"])
			. size()
		)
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
		_check(
			"Greet runs and its reply shows in the reply strip", _person_open() and _win.current().reply_text() != ""
		)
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
	_check(
		"each side shows its arts as painted slots",
		(
			_fight.art_slots("A").size() > 0
			and _fight.art_slots("B").size() > 0
			and _fight.art_slots("A").all(func(sl): return sl.icon != null)
		)
	)
	await _shot(dir, "28-fight-start", tag)
	await _key(KEY_3)
	await _key(KEY_SPACE)
	await _seconds(0.8)
	await _shot(dir, "29-fight-playing", tag)
	_check(
		"art slots charge and fire during playback",
		_fight.art_slots("A").any(func(sl): return sl.charge < 1.0 or sl.flash > 0.0)
	)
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
	_check(
		"the fight screen has its ui_hud.json settings (it was configured before they loaded)",
		(
			_fight.log_button("summary") != null
			and table.size() > 1
			and chips.all(func(c): return c.icon != null or not table.has(str(c.short)))
		)
	)
	var ids: PackedStringArray = view.line_ids()
	_check(
		"the ended fight's log starts with the result and its reasons",
		ids.size() > 1 and ids[0] == "result" and view.line_text(0).contains(";")
	)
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
		_check(
			"clicking a folded line opens its repeats",
			view.line_ids().size() > before and view.selected_id() == ids[folded]
		)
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
	_check(
		"Full shows one line per pulse with health and linh lực after",
		full_ids.size() > 1 and full_ids[1].begins_with("f:") and view.line_text(1).contains(_t("ui.fight.linh_luc"))
	)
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
	get_viewport().push_input(motion, true)  # layout coordinates (the UI scale stretches the window)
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
		_check(
			(
				"hovering a Places row shows the whole row (opened: %s; %s)"
				% [
					str(_tips.chain.levels[0].content.get("title", "")) if _tips.is_open() else "none",
					_demo_under(plist.get_global_transform() * plist.get_item_rect(row_i).get_center())
				]
			),
			_tips.is_open() and str(_tips.chain.levels[0].content.get("title", "")) == plist.get_item_text(row_i)
		)
		await _move(_map.get_global_rect().get_center() + Vector2(0, 160))
		await _seconds(0.6)
		plist.select(row_i)
		plist.grab_focus()
		await _frames(2)
		await _key(KEY_Q)
		_check(
			"Q on the list opens the selected row's tooltip",
			(
				_tips.chain.is_locked()
				and str(_tips.chain.levels[0].content.get("title", "")) == plist.get_item_text(row_i)
			)
		)
		await _key(KEY_ESCAPE)
		_check(
			"Esc closes that tooltip and focus goes back to the list",
			not _tips.is_open() and get_viewport().gui_get_focus_owner() == plist
		)
	var target: String = _nearest_known_place()
	if target != "":
		_places.select_place(target)
		await _wait_map()  # the glide runs on real time: wait until the map is at rest
		_check(
			"selecting a row centres the map at region zoom (%.1f px per tile)" % _map.tile_scale(),
			_map.is_region_zoom() and _map.tile_scale() >= 11.9
		)
		await _shot(dir, "20-places-panel", tag)
		var travel_btn: Button = null
		for b in _places.find_children("*", "Button", true, false):
			if b.text == _t("ui.map.travel_here"):
				travel_btn = b
		if travel_btn != null:
			await _click(travel_btn.get_global_rect().get_center())
			_check(
				"Travel here opens the comparison with Travel preselected",
				_comparison.visible and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + target
			)
			# Travel with the panel open: after the season it must describe the new place, not the old one.
			_comparison.confirm()
			await _demo_wait_cooldown()
			_try_end_turn()
			await _wait_job()
			await _frames(3)
			var now_at: String = str(GameQuery.here(session).get("name", ""))
			_check(
				"after travelling with Places open it shows the new place (%s)" % now_at,
				_places.visible and _places.here_name() == now_at
			)
			await _demo_close_centre()
			await _demo_answer_events(dir, tag)
			if not _places.visible:
				await _key(KEY_P)
	if _places.visible:
		var list: ItemList = _places.find_children("*", "ItemList", true, false)[0]
		var row: String = _nearest_known_place()
		if row != "":
			_places.select_place(row)  # the rebuild after the journey leaves no row selected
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
	var area_before: int = (
		_map.visible_bubbles().filter(func(b): return b.kind != "player" and b.kind != "abode").size()
	)
	_check("continent zoom shows no area bubbles", area_before == 0)
	var z0: float = _map.tile_scale()
	await _key(KEY_EQUAL)
	await _wait_map()
	_check(
		"+ zooms in one step (%.2f -> %.2f px per tile)" % [z0, _map.tile_scale()],
		_map.tile_scale() > z0 * 1.2 and not _map.is_region_zoom()
	)
	for i in 8:  # step in until the relief leads (Map zoom: the transition band)
		if _map.is_region_zoom():
			break
		await _key(KEY_EQUAL)
		await _wait_map()
	_check(
		(
			"stepping in crosses the band to region zoom (%.2f px per tile, relief %.2f)"
			% [_map.tile_scale(), _map.near_weight()]
		),
		_map.is_region_zoom() and _map.drawn_layer() == "near"
	)
	_toggle_zoom()  # back to the fit, then Region view: a glide to region zoom around the player (+ and - zoom about the centre)
	await _wait_map()
	_toggle_zoom()
	await _wait_map()
	_check(
		"Region view glides to region zoom around you (%.1f px per tile)" % _map.tile_scale(),
		_map.is_region_zoom() and _map.tile_scale() >= 11.9
	)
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
		_check(
			"a bubble at another place opens the comparison with Travel preselected",
			(
				_comparison.visible
				and _comparison.selected_id() == TurnController.FOCUS_TRAVEL + ":" + str(away[0].place_id)
			)
		)
		await _shot(dir, "17-bubble-elsewhere-comparison", tag)
		await _key(KEY_ESCAPE)
		_check("Esc closes the comparison without changing the focus", not _comparison.visible)
	# bubbles are rebuilt on every refresh: look them up again after each action
	var mine: Array = _map.visible_bubbles().filter(
		func(b): return b.kind != "player" and b.kind != "abode" and b.place_id == here
	)
	if not mine.is_empty():
		var mine_kind: String = mine[0].kind
		(mine[0] as Control).grab_focus()
		await _frames(2)
		await _key(KEY_ENTER)
		_check(
			"Enter on a focused bubble here acts like a click (%s)" % mine_kind,
			_panel.visible or _comparison.visible or _win.visible or _full.visible
		)
		await _shot(dir, "18-bubble-here", tag)
		await _key(KEY_ESCAPE)
	var me: Array = _map.visible_bubbles().filter(func(b): return b.kind == "player")
	if not me.is_empty():
		var at_me: Vector2 = (me[0] as Control).get_global_rect().get_center()
		await _click(at_me)
		_check(
			(
				"clicking your bubble opens the character sheet (window %s; %s)"
				% [_win.current_kind() if _win.visible else "closed", _demo_under(at_me)]
			),
			_win.visible and _win.current_kind() == "character"
		)
		await _key(KEY_ESCAPE)
	_end_turn.grab_focus()
	await _frames(2)
	var zr: float = _map.tile_scale()
	await _key(KEY_MINUS)
	await _wait_map()
	_check("- zooms out one step", _map.tile_scale() < zr * 0.85)
	await _key(KEY_0)
	await _wait_map()
	_check(
		"0 returns to the fit: continent zoom with the political map",
		not _map.is_region_zoom() and _map.drawn_layer() == "far" and _map.politics_probe(1).bold > 0
	)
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
	return (
		"hovered: %s %s at %s, real cursor at %s"
		% [
			str(h.get_path()) if h != null else "none",
			str(h.get("kind")) if h != null and h.get("kind") != null else "",
			str(at),
			str(get_global_mouse_position())
		]
	)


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


func _prepare_full_screen(for_fixture: bool = false) -> void:
	_win.close_panel()
	_panel.close_panel()
	_places.close_panel()
	_tips.close_all()
	var is_compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	var rm: bool = bool(_settings.value("reduced_motion")) if _settings != null else false
	var cb: bool = (str(_settings.value("colourblind")) == "red_green") if _settings != null else false
	for sc in [_tribulation_screen, _succession_screen, _refining_screen, _talisman_screen, _dao_do_screen]:
		sc.compact = is_compact
	_talisman_screen.layout_w = get_viewport_rect().size.x
	_dao_do_screen.set_accessibility(rm, cb)
	if not for_fixture:
		_refining_screen.reduced_motion = rm
		if _settings != null:
			_talisman_screen.apply_player_settings(_settings)
	if _auction_screen != null and is_instance_valid(_auction_screen):
		_auction_screen.compact = is_compact
		_auction_screen.cfg = _wcfg
		if not for_fixture:
			_auction_screen.reduced_motion = rm
			_auction_screen.colourblind = cb
			_auction_screen.apply_stone_format(_stone_format())


## Opens full screen [param kind] (the abode, Đạo Đồ, tribulation, succession): Z6 windows and places close; Z1 stays.
func _open_full(kind: String, subject: String = "", section: String = "") -> void:
	if _busy():
		return
	_wiki_suspended_full = false
	_close_context_menu()
	_prepare_full_screen(false)
	if _full.open(kind, subject, section):
		_screen_open_id += 1
		if kind == "abode":
			_mark_first_step_done("abode")
			_last_abode_hint_section = section if section != "" else "home"
		var post_death_succ: bool = kind == "succession" and _needs_succession()
		_sync_succession_chrome(post_death_succ)
		_set_zones_shown(false)
		_sync_full_header_resources()
		_position_alert_row()
		_update_hint_banner_visibility()
		_refresh_onboarding_hint()
		_layout_bottom_toolbar()
		_sync_music_context()
		if (
			kind == "abode"
			and section != ""
			and _abode_screen != null
			and is_instance_valid(_abode_screen)
			and _abode_screen.has_method("jump_to")
		):
			_abode_screen.call("jump_to", section)
			_abode_screen.call_deferred("jump_to", section)


## Opens full screen [param kind] directly from a display-only fixture view (screenshot runs).
func _open_full_fixture(kind: String, v: Dictionary) -> void:
	_prepare_full_screen(true)
	_full.open_view(kind, v)
	var post_death_succ: bool = (
		kind == "succession" and str(v.get("status", KarmicRules.STATUS_SUCCESSION)) == KarmicRules.STATUS_SUCCESSION
	)
	_sync_succession_chrome(post_death_succ)
	_set_zones_shown(false)
	_position_alert_row()
	_update_hint_banner_visibility()
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()


## Hides `← Back to map` and alive Z1 character vitals while post-death SuccessionScreen is open (`MP-33`).
func _sync_succession_chrome(in_post_death_succession: bool) -> void:
	if _z1_boxes != null and is_instance_valid(_z1_boxes):
		_z1_boxes.visible = not in_post_death_succession
	if _full != null and is_instance_valid(_full):
		if _full.has_method("set_back_visible"):
			_full.call("set_back_visible", not in_post_death_succession)
		else:
			var left_slot: Node = _full.find_child("TopLeftSlot", true, false)
			if left_slot != null and left_slot.get_child_count() > 0 and left_slot.get_child(0) is Control:
				(left_slot.get_child(0) as Control).visible = not in_post_death_succession


## True when this Continue playthrough is awaiting succession (ADR-0006: reads via GameQuery only;
## ADR-0011 §5.3: strictly KarmicRules.STATUS_SUCCESSION, no stale "awaiting_succession" alias).
func _needs_succession() -> bool:
	return (
		session != null
		and not _busy()
		and str(GameQuery.playthrough_meta(session).get("playthrough_status", "")) == KarmicRules.STATUS_SUCCESSION
	)


## True when the active playthrough is in `"ended"` read-only mode (ADR-0011 §5.3).
func _is_ended_playthrough() -> bool:
	return (
		session != null
		and not _busy()
		and str(GameQuery.playthrough_meta(session).get("playthrough_status", "")) == KarmicRules.STATUS_ENDED
	)


## True when the active playthrough concluded via Upper Realm Ascension (ADR-0006: reads via GameQuery only).
func _is_ascended_playthrough() -> bool:
	return (
		session != null
		and not _busy()
		and bool(GameQuery.playthrough_meta(session).get("ascended", false))
	)


## Builds the read-only TribulationScreen snapshot for [param subject] ("confirm", "ascension", or "result").
func _tribulation_view(subject: String) -> Dictionary:
	return _WindowRouter.build_tribulation_view(
		session, subject, _loc(), _pending_bt_args, _is_live_interactive_run()
	)


## Hands off a recorded tribulation wave to [FightScreen] for pulse-by-pulse playback.
func _on_tribulation_watch_fight(wave_index: int, fight_data: Dictionary) -> void:
	if _busy():
		return
	var replay: Dictionary = (
		(fight_data.fight as Dictionary).duplicate(true)
		if (fight_data.get("fight") is Dictionary and bool((fight_data.fight as Dictionary).get("ok", false)))
		else _build_tribulation_replay(fight_data)
	)
	replay["is_tribulation"] = true
	if not replay.has("tribulation_wave"):
		replay["tribulation_wave"] = wave_index + 1
	if not replay.has("place_continent_id") or not replay.has("region_id"):
		var here_pl: Dictionary = GameQuery.here(session)
		if not replay.has("place_continent_id"):
			replay["place_continent_id"] = int(here_pl.get("continent_id", -1))
		if not replay.has("region_id"):
			replay["region_id"] = str(here_pl.get("region_id", ""))
	var boss_id: String = str(fight_data.get("boss_id", ""))
	if boss_id != "" and replay.get("b") is Dictionary:
		var side_b: Dictionary = replay["b"] as Dictionary
		var cur_p: Variant = side_b.get("portrait", {})
		if not (cur_p is Dictionary) or (cur_p as Dictionary).is_empty():
			side_b["portrait"] = {"tribulation": boss_id, "phase": 1}
		elif str((cur_p as Dictionary).get("tribulation", "")) != "":
			var p_dict: Dictionary = (cur_p as Dictionary).duplicate()
			p_dict["phase"] = 1
			side_b["portrait"] = p_dict
	_tips.close_all()
	_return_to_tribulation = true
	_open_fight_screen(
		replay,
		_t(
			"ui.map.heavenly_tribulation",
			{"p0": str(fight_data.get("header", _t("ui.map.wave", {"p0": wave_index + 1})))}
		),
		true
	)


## Constructs a FightScreen-compatible dictionary from a tribulation wave summary (read-only).
func _build_tribulation_replay(w: Dictionary) -> Dictionary:
	var rows: Array = []
	for raw_r in Array(w.get("log_rows", [])):
		if raw_r is FightLogRow:
			var row: FightLogRow = raw_r as FightLogRow
			rows.append(
				{
					"kind": FightLogRow.Kind.keys()[row.kind].to_lower(),
					"t_ms": row.t_ms,
					"side": row.side,
					"other": row.other,
					"art": str(row.art_id),
					"hit_kind": str(row.hit_kind),
					"values": Array(row.values)
				}
			)
		elif raw_r is Dictionary:
			rows.append((raw_r as Dictionary).duplicate(true))
	var me: Dictionary = GameQuery.player(session)
	var empty_side := func(nm: String, rlm: String, p: Dictionary) -> Dictionary:
		return {
			"name": nm,
			"realm": rlm,
			"roots": "",
			"portrait": p,
			"diagram": {},
			"diagram_lines": [],
			"arts": [],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"block": 0.0,
			"evade": 0.0,
			"crit": 0.0,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"sheet":
			{
				"ward_pts": 0.0,
				"ward_layer": 0,
				"drain": 0.0,
				"resist": {},
				"soul_res": 0.0,
				"divine_sense": 0.0,
				"crit_mult": 1.5,
				"hregen": 0.0,
				"healing": 1.0,
				"power": ""
			}
		}
	var here_pl: Dictionary = GameQuery.here(session)
	var boss_id: String = str(w.get("boss_id", ""))
	return {
		"ok": true,
		"rows": rows,
		"a":
		empty_side.call(
			str(me.get("name", _t("ui.fight.you"))), str(me.get("realm_label", "")), Dictionary(me.get("portrait", {}))
		),
		"b":
		empty_side.call(
			str(w.get("boss_name", w.get("boss_id", _t("ui.map.tribulation_boss")))),
			_t("ui.map.heavenly_tribulation_2"),
			{"tribulation": boss_id, "phase": 1} if boss_id != "" else {}
		),
		"winner": str(w.get("winner", "A")),
		"ending": str(w.get("ending", "knockout")),
		"seconds": float(w.get("seconds", 0.0)),
		"place_continent_id": int(here_pl.get("continent_id", -1)),
		"region_id": str(here_pl.get("region_id", "")),
		"is_tribulation": true,
	}


## Continues after viewing a Heavenly Tribulation result: opens Succession on Continue-mode death or Ascension, else returns to map.
func _on_tribulation_continue(survived: bool) -> void:
	if _needs_succession():
		_open_full("succession")
		_sync_music_context()
		return
	_close_full()
	if _is_ended_playthrough():
		_sync_music_context()
		var end_lines: Array = (
			[_t("ui.map.fallen_under_heavenly_tribulation")]
			if not survived
			else [_tf("ui.trib.ascension_completed_summary", "You ascended to the Upper Realm.")]
		)
		_centre_summary(_t("ui.map.this_life_has_ended"), end_lines)
	elif not survived:
		_centre_summary(_t("ui.map.this_life_has_ended"), [_t("ui.map.fallen_under_heavenly_tribulation")])


# --- Display-only Fixtures for Run-and-Observe Screenshots (AC-TK-80..83, AC-CK-18..19) ------------------------------


func _tribulation_confirm_fixture(step_id: String = "nguyen_anh_to_hoa_than") -> Dictionary:
	var cfg: Dictionary = TribulationRules.config(gd)
	var step: Dictionary = TribulationRules.step_by_id(gd, step_id)
	var pool: Array = []
	for b in TribulationRules.bosses_for_step(gd, step_id):
		var rew: Dictionary = b.get("reward", {}) if b.get("reward") is Dictionary else {}
		var art_names: Array = []
		for ra in Array(b.get("build", {}).get("arts", [])):
			if ra is Dictionary:
				art_names.append(str((ra as Dictionary).get("lib", (ra as Dictionary).get("id", ""))))
		var eff_names: Array = []
		for raw_ef in Array(b.get("build", {}).get("effects", [])):
			if raw_ef is String and not (raw_ef as String).is_empty():
				eff_names.append(raw_ef as String)
		pool.append(
			{
				"id": str(b.get("id", "")),
				"name": str(b.get("name", "")),
				"lore": str(b.get("lore", "")),
				"tactical_note": str(b.get("tactical_note", "")),
				"main_kind": str(b.get("main_kind", "")),
				"weight": float(b.get("weight", 1.0)),
				"boss_pool_mult": float(b.get("boss_pool_mult", 1.0)),
				"off_estimate": float(b.get("off_estimate", 0.0)),
				"ehp_estimate": float(b.get("ehp_estimate", 0.0)),
				"off_shares": Dictionary(b.get("off_shares", {})).duplicate(true),
				"resist": Dictionary(b.get("resist", {})).duplicate(true),
				"arts": art_names,
				"effects": eff_names,
				"reward_label": str(rew.get("label", str(rew.get("template", "")))),
				"reward_boss_id": str(b.get("id", "")),
				"provisional": bool(b.get("provisional", false))
			}
		)
	var is_na: bool = step_id == "ket_dan_to_nguyen_anh"
	var wcnt: int = int(step.get("wave_count", 2 if is_na else 3))
	return {
		"mode": "confirm",
		"chance": 0.310 if is_na else 0.222,
		"backlash": 12.0,
		"pill": "Hóa Anh Đan" if is_na else "Hóa Thần Đan",
		"pill_quality": 3,
		"talisman": "held",
		"confirm_bare": false,
		"use_talisman": true,
		"burn_life": false,
		"preview":
		{
			"enabled": true,
			"active": true,
			"step_id": step_id,
			"step_name": str(step.get("name", "")),
			"step_lore": str(step.get("lore", "")),
			"baseline_ref": TribulationRules.step_baseline_ref(cfg, step).duplicate(true),
			"tempered_buff_w": TribulationRules.step_tempered_buff_w(cfg, step),
			"from_realm": str(step.get("from_realm", "ket_dan" if is_na else "nguyen_anh")),
			"to_realm": str(step.get("to_realm", "nguyen_anh" if is_na else "hoa_than")),
			"wave_count": wcnt,
			"pool": pool,
			"has_escape_art": true,
			"escape_warning": "Escape arts cannot flee a Heavenly Tribulation — fleeing fails the tribulation.",
			"setup":
			{
				"realm_index": 2 if is_na else 3,
				"realm_label": "Kết Đan Đại viên mãn" if is_na else "Nguyên Anh Đại viên mãn",
				"vitality": 0.96,
				"diagram_id": "ngu_hanh_tran",
				"place_id": "pl_1",
				"place_tags": ["vein", "tribulation"],
				"arts": ["iron-spark", "forked-light", "bone-turning-palm", "wind-escape"],
				"talismans": {"loi_phu": 2, "kim_giap_phu": 1}
			}
		}
	}


func _tribulation_result_fixture(step_id: String = "nguyen_anh_to_hoa_than") -> Dictionary:
	var cfg: Dictionary = TribulationRules.config(gd)
	var step: Dictionary = TribulationRules.step_by_id(gd, step_id)
	var step_w: float = TribulationRules.step_tempered_buff_w(cfg, step)
	var buff: Dictionary = Dictionary(step.get("tempered_buff", {})).duplicate(true)
	buff["step_id"] = step_id
	buff["budget_w"] = step_w
	var bosses: Array = TribulationRules.bosses_for_step(gd, step_id)
	var pick_kind := func(kind: String, fallback: Dictionary) -> Dictionary:
		for b in bosses:
			if b is Dictionary and str((b as Dictionary).get("main_kind", "")) == kind:
				return b as Dictionary
		return fallback
	var b0: Dictionary = pick_kind.call(
		"body",
		{
			"id": "tk_kim_loi_ton",
			"name": "Kim Lôi Tôn",
			"main_kind": "body",
			"boss_pool_mult": 1.15,
			"reward": {"kind": "material", "template": "loi_kich_moc", "qty": 3, "rarity": 4, "label": "Lôi Kích Mộc ×3"}
		}
	)
	var b1: Dictionary = pick_kind.call(
		"qi",
		{
			"id": "tk_thien_hoa_kiem",
			"name": "Thiên Hỏa Kiếp",
			"main_kind": "qi",
			"boss_pool_mult": 1.10,
			"reward": {"kind": "material", "template": "dia_hoa_tinh", "qty": 4, "rarity": 4, "label": "Địa Hỏa Tinh ×4"}
		}
	)
	var b2: Dictionary = pick_kind.call(
		"soul",
		{
			"id": "tk_tam_ma_loi_anh",
			"name": "Tâm Ma Lôi Ảnh",
			"main_kind": "soul",
			"boss_pool_mult": 1.05,
			"reward": {"kind": "pill", "template": "dinh_than_dan", "qty": 2, "rarity": 4, "label": "Định Thần Đan ×2"}
		}
	)
	var waves := [
		{
			"wave": 1,
			"boss_id": str(b0.get("id", "")),
			"boss_name": str(b0.get("name", "")),
			"main_kind": str(b0.get("main_kind", "body")),
			"m_eff": float(b0.get("boss_pool_mult", 1.15)),
			"m_capped": false,
			"start_h": 1.0,
			"start_q": 1.0,
			"fight_seed": 1101,
			"winner": "A",
			"ending": "knockout",
			"seconds": 21.5,
			"health_end": 4200.0,
			"health_max": 6400.0,
			"qi_end": 1200.0,
			"qi_max": 2600.0,
			"deciding_layer": 0,
			"log_rows": [],
			"cleared": true
		},
		{
			"wave": 2,
			"boss_id": str(b1.get("id", "")),
			"boss_name": str(b1.get("name", "")),
			"main_kind": str(b1.get("main_kind", "qi")),
			"m_eff": float(b1.get("boss_pool_mult", 1.10)) * 1.5,
			"m_capped": false,
			"start_h": 0.65625,
			"start_q": 0.742,
			"fight_seed": 2202,
			"winner": "A",
			"ending": "knockout",
			"seconds": 28.4,
			"health_end": 2500.0,
			"health_max": 6400.0,
			"qi_end": 880.0,
			"qi_max": 2600.0,
			"deciding_layer": 1,
			"log_rows": [],
			"cleared": true
		},
		{
			"wave": 3,
			"boss_id": str(b2.get("id", "")),
			"boss_name": str(b2.get("name", "")),
			"main_kind": str(b2.get("main_kind", "soul")),
			"m_eff": float(b2.get("boss_pool_mult", 1.05)) * 2.25,
			"m_capped": false,
			"start_h": 0.3906,
			"start_q": 0.618,
			"fight_seed": 3303,
			"winner": "A",
			"ending": "knockout",
			"seconds": 36.2,
			"health_end": 940.0,
			"health_max": 6400.0,
			"qi_end": 410.0,
			"qi_max": 2600.0,
			"deciding_layer": 2,
			"log_rows": [],
			"cleared": true
		},
	]
	var wcnt: int = int(step.get("wave_count", 2 if step_id == "ket_dan_to_nguyen_anh" else 3))
	if wcnt < waves.size():
		waves = waves.slice(0, wcnt)
	var picked_bosses: Array = [b0, b1, b2].slice(0, waves.size())
	var choices: Array = []
	for pb in picked_bosses:
		var rew_c: Dictionary = Dictionary(pb.get("reward", {})).duplicate(true)
		rew_c["boss_id"] = str(pb.get("id", ""))
		choices.append(rew_c)
	return {
		"mode": "result",
		"tribulation_id": 77421,
		"step_id": step_id,
		"step_name": str(step.get("name", "")),
		"tempered_buff_w": step_w,
		"wave_count": waves.size(),
		"waves_cleared": waves.size(),
		"survived": true,
		"waves": waves,
		"tempered_buff": buff,
		"pending_reward": {"step_id": step_id, "choices": choices, "buff": buff},
		"reward_choices": choices,
		"reward_claimed": false,
		"notes": ["All %d waves cleared under Foreseen no-heal rules; full vitality restored on ascension." % waves.size()]
	}


func _codex_fixture(active_book_id: String = "secrets") -> Dictionary:
	var ach_fx: Dictionary = _achievements_fixture()
	var books := [
		{
			"id": "recipes",
			"name": "Đan & Khí Phương (Recipes)",
			"effect": "Known recipes appear in the craft list from day one; materials, skill and odds stay unchanged.",
			"seen": 2,
			"known": 4,
			"total": 6
		},
		{
			"id": "variants",
			"name": "Biến Dị Linh Căn (Variant Roots)",
			"effect": "Seen: description. Known: formation conditions.",
			"seen": 2,
			"known": 1,
			"total": 3
		},
		{
			"id": "secrets",
			"name": "Bí Cảnh & Bí Mật (Secrets & Hidden Places)",
			"effect": "Known: lore and candidate regions/sites as rumours (never this game's rolled site).",
			"seen": 1,
			"known": 1,
			"total": 2
		},
		{
			"id": "cast",
			"name": "Nhân Vật Chí (Fixed Cast)",
			"effect": "Profile and fates across past lives.",
			"seen": 4,
			"known": 2,
			"total": 6
		},
		{
			"id": "history",
			"name": "Cổ Sử (World History)",
			"effect": "Learned history and uncovered hidden annals readable from the start.",
			"seen": 1,
			"known": 3,
			"total": 4
		},
		{
			"id": "techniques",
			"name": "Công Pháp (Techniques)",
			"effect": "Cultivation manuals, secret arts, and their requirements recorded across your journeys.",
			"seen": 3,
			"known": 2,
			"total": 5
		},
		{
			"id": "items",
			"name": "Danh Bảo (Named Items)",
			"effect": "Relics, artifacts, and storied gear recorded across your journeys.",
			"seen": 2,
			"known": 1,
			"total": 3
		},
		{
			"id": "beasts",
			"name": "Linh Thú (Spirit Beasts)",
			"effect": "Kinds and taming traits.",
			"seen": 1,
			"known": 1,
			"total": 2
		},
		{
			"id": "herbs",
			"name": "Linh Thảo (Herbs)",
			"effect": "Elements, ages and uses.",
			"seen": 1,
			"known": 5,
			"total": 6
		},
		{
			"id": "lives",
			"name": "Ký Lục Kiếp Trước (Lives)",
			"effect": "Epitaph, chronicle summary, realm, age and cause of death of every life.",
			"seen": 0,
			"known": 2,
			"total": 2
		},
		{
			"id": "achievements",
			"name_key": "ui.codex.book.achievements",
			"name": "Achievements (Thành Tựu)",
			"effect": "",
			"counts_for_karma": false,
			"has_known_tier": false,
			"earned": int(ach_fx.get("earned_count", 0)),
			"total": int(ach_fx.get("total", 0))
		},
	]
	var sec_eff := "Known: lore and candidate regions/sites as rumours (never this game's rolled site)."
	var by_book := {
		"secrets":
		{
			"id": "secrets",
			"name": "Bí Cảnh & Bí Mật (Secrets & Hidden Places)",
			"effect": sec_eff,
			"seen": 1,
			"known": 1,
			"total": 2,
			"entries":
			[
				{
					"id": "R-1",
					"book": "secrets",
					"level": "known",
					"title": "Hàn Băng Cổ Điện (Ancient Frost Hall)",
					"desc":
					"An ancient frost-vein sanctum buried beneath northern glaciers, sealed by a Fourth-Order array.",
					"effect": sec_eff,
					"first_year": 1242,
					"first_life": "Lâm Phong",
					"candidates":
					[
						{"index": 0, "region_id": 1, "region_name": "Bắc Hàn", "tile": [12, 34]},
						{"index": 1, "region_id": 2, "region_name": "Tuyết Nguyên", "tile": [48, 29]},
						{"index": 2, "region_id": 5, "region_name": "Hàn Sơn", "tile": [71, 63]}
					],
					"candidate_regions":
					[
						{"region_id": 1, "region_name": "Bắc Hàn"},
						{"region_id": 2, "region_name": "Tuyết Nguyên"},
						{"region_id": 5, "region_name": "Hàn Sơn"}
					]
				},
				{
					"id": "R-3",
					"book": "secrets",
					"level": "seen",
					"title": "U Minh Đạo Tích (Nether Dao Vestige)",
					"desc": "Whispered of by wandering diviners; said to open only after a great storm.",
					"effect": sec_eff,
					"first_year": 1355,
					"first_life": "Trần Hạo"
				},
			]
		},
		"lives":
		{
			"id": "lives",
			"name": "Ký Lục Kiếp Trước (Lives)",
			"effect": "Epitaph, chronicle summary, realm, age and cause of death of every life.",
			"seen": 0,
			"known": 2,
			"total": 2,
			"entries":
			[
				{
					"playthrough_id": "pt_1",
					"mode": "one_life",
					"name": "Lâm Phong",
					"realm_label": "Trúc Cơ Hậu Kỳ",
					"age": 142.0,
					"year": 1326,
					"cause": "Old age",
					"epitaph": "Walked softly through frost and left three disciples to guard the pass.",
					"chronicle_summary": "Reached Foundation Establishment; charted Bắc Hàn."
				},
				{
					"playthrough_id": "pt_2",
					"mode": "continue",
					"name": "Trần Hạo",
					"realm_label": "Nguyên Anh Đại Viên Mãn",
					"age": 488.0,
					"year": 1410,
					"cause": "Heavenly Tribulation (Wave 3)",
					"epitaph": "Stood beneath the ninefold thunder without retreating a step.",
					"chronicle_summary": "Formed Golden Core and Nascent Soul; challenged Deity Transformation."
				},
			]
		},
	}
	return {
		"active_book": active_book_id,
		"books": books,
		"by_book": by_book,
		"achievements": ach_fx,
		"total_entries": 38,
		"lives_count": 2,
		"notice": ""
	}


func _achievements_fixture() -> Dictionary:
	var earned_records := {
		"truc_co": {"life": "Lâm Phong", "year": 1218, "age": 34},
		"thieu_nien_truc_co": {"life": "Lâm Phong", "year": 1218, "age": 34},
		"ket_dan": {"life": "Trần Hạo", "year": 1345, "age": 92},
		"dan_su": {"life": "Lâm Phong", "year": 1264, "age": 80},
		"ngu_thu": {"life": "Lâm Phong", "year": 1225, "age": 41},
		"tan_tu_ket_dan": {"life": "Trần Hạo", "year": 1345, "age": 92},
		"khai_mo_dao_an": {"life": "Trần Hạo", "year": 1360, "age": 107}
	}
	var fx_store := AchievementStore.new("")
	for aid in earned_records:
		fx_store.earn(aid, earned_records[aid])
	fx_store.meta["hoa_than_root_tiers"] = [1, 3]
	var av: Dictionary = GameQuery.achievements_view(null, Achievements.new(gd, fx_store))
	av["eligibility"] = {
		"can_earn_normal": true,
		"can_earn_one_life": false,
		"can_earn_tribulation": false,
		"birth_mode": "thien_dinh",
		"cheated": false,
		"playthrough_mode": "one_life",
		"death_reloaded": true,
		"tribulation_enabled": false,
		"reason_entries":
		[
			{"reason_key": "ui.achievements.eligibility.death_reloaded", "params": {}},
			{"reason_key": "ui.achievements.eligibility.tribulation_off", "params": {}}
		],
		"reasons":
		[
			"One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked.",
			"Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked."
		]
	}
	return av


static func _achievement_toast_fixture() -> Array[Dictionary]:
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
			"age": 34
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
			"age": 34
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
			"age": 88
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
			"age": 88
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
		"deceased_name": "Lâm Phong",
		"deceased_realm_index": 3,
		"deceased_realm_label": "Nguyên Anh",
		"deceased_age": 264,
		"deceased_portrait": {
			"id": "fixture_lam_phong",
			"sex": "m",
			"look": "elder",
			"dress": "bang_tam",
			"tier": "high",
			"aged_old": true,
		},
		"epitaph":
		"Here rests Lâm Phong of Băng Tâm Các, who broke through three great realms and tempered his blade against the northern winds before falling at year 1388.",
		"karma": 5,
		"karma_earned": 3,
		"birth_mode": "thien_dinh",
		"total_perks": 8,
		"heirs":
		[
			{
				"id": "h_lk",
				"name": "Lâm Tiểu Vũ",
				"relation": "child",
				"realm_index": 0,
				"realm_label": "Luyện Khí Tầng 7",
				"age": 24.0,
				"sect_id": "s_bt",
				"sect_name": "Băng Tâm Các",
				"place_id": "p_1",
				"place_name": "Hàn Sơn Thành",
				"cost": 0,
				"affordable": true,
				"greyed": false,
				"unheld_perks": 8,
				"notable_ties": [{"id": "n1", "name": "Sở Ngọc Hồ", "kinds": ["master"]}],
				"portrait": portraits[0]
			},
			{
				"id": "h_kd",
				"name": "Lý Thanh Huyền",
				"relation": "disciple",
				"realm_index": 2,
				"realm_label": "Kết Đan Sơ Kỳ",
				"age": 72.0,
				"sect_id": "s_bt",
				"sect_name": "Băng Tâm Các",
				"place_id": "p_2",
				"place_name": "Tuyết Cốc",
				"cost": 3,
				"affordable": true,
				"greyed": false,
				"unheld_perks": 6,
				"notable_ties": [{"id": "n2", "name": "Mạc Vô Trần", "kinds": ["rival"]}],
				"portrait": portraits[1]
			},
			{
				"id": "h_na",
				"name": "Chu Vô Nhai",
				"relation": "child & disciple",
				"realm_index": 3,
				"realm_label": "Nguyên Anh Sơ Kỳ",
				"age": 186.0,
				"sect_id": "s_bt",
				"sect_name": "Băng Tâm Các",
				"place_id": "p_3",
				"place_name": "Thiên Xu Phong",
				"cost": 6,
				"affordable": false,
				"greyed": true,
				"unheld_perks": 5,
				"notable_ties": [{"id": "n3", "name": "Băng Tâm Lão Tổ", "kinds": ["kin"]}],
				"portrait": portraits[2]
			},
		],
		"lineage":
		{
			"sect_id": "s_bt",
			"sect_name": "Băng Tâm Các",
			"sect_alive": true,
			"clan_region_id": "r_1",
			"clan_surname": "Lâm",
			"clan_available": true,
			"cost": 3,
			"affordable": true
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
		"text":
		"Giữa rừng thông sương phủ, Lục Vô Tâm (Trúc Cơ Trung Kỳ) cùng hai tên đồ đệ Lạc Hà Phái bất ngờ vây kín lối mòn. Hắn lạnh giọng đòi lại quyển cổ phổ không chữ mà ngươi tìm thấy ở bến Ngư Ca.",
		"choices":
		[
			{
				"label": "Vận thần thức soi thấu trận pháp mai phục rồi phá vòng vây",
				"affordable": true,
				"disable_reason": "",
				"trait_badge": "",
				"always_costs": [],
				"check": {"type": "stat", "stat": "than_thuc", "difficulty": 50},
				"check_breakdown":
				{
					"type": "stat",
					"stat": "than_thuc",
					"difficulty": 50.0,
					"chance": 0.60,
					"lines":
					["Thần thức cơ bản: 60", "Độ khó kiểm tra: 50", "Khí vận (50): +0%", "Xác suất thành công: 60%"]
				},
				"fight_odds": {},
				"situation": "foreseen",
				"outcome_summary": "Thành công: +180 tu vi, mở manh mối N-lang_dao-03 | Thất bại: -15% khí huyết",
				"hidden": false,
				"deadly": false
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
				"fight_odds":
				{
					"enemy_id": "npc_luc_vo_tam",
					"enemy_name": "Lục Vô Tâm",
					"chance": 0.58,
					"player_power": 142.0,
					"enemy_power": 128.0,
					"situation": "ambush"
				},
				"situation": "ambush",
				"outcome_summary":
				"Thành công: +240 linh thạch (túi đối thủ), Định đoạt sinh tử | Thất bại: trọng thương",
				"hidden": false,
				"deadly": false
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
				"deadly": true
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
				"deadly": false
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
				"deadly": false
			},
		]
	}
	return {
		"event": ev,
		"odds":
		[
			{"ok": true, "chance": 0.60, "text": "Thần thức 60 vs 50 (Khí vận 50 -> 60%)", "reason": ""},
			{"ok": true, "chance": 0.58, "text": "Giao đấu: chiến lực 142 vs 128 (Phục kích)", "reason": ""},
			{"ok": true, "chance": -1.0, "text": "Không kiểm tra — kết quả ẩn, nguy cơ tử vong", "reason": ""},
			{"ok": true, "chance": -1.0, "text": "Không kiểm tra — kết quả ẩn", "reason": ""},
			{"ok": false, "chance": -1.0, "text": "", "reason": "Không đủ linh thạch (cần 500 LT, hiện có 120 LT)"},
		]
	}


func _event_mercy_fixture() -> Dictionary:
	return {
		"title": "Hẻm Núi Tùng Đào — Kết Cục Giao Đấu",
		"check_line": "◆ Giao đấu · Thắng lợi trước Lục Vô Tâm (Tỉ lệ 58% · Phục kích / ambush)",
		"outcome_text":
		"Kiếm quang xuyên qua màn sương, chém vỡ hộ thân linh phù của Lục Vô Tâm. Hắn quỳ sụp trên phiến đá xanh, pháp bảo vỡ nát, miệng trào máu tươi nhưng vẫn trừng mắt nhìn ngươi không chịu khuất phục.",
		"effect_lines":
		[
			"Thu được +180 linh thạch từ túi trữ vật của Lục Vô Tâm (other_purse).",
			"Khí huyết tiêu hao -12% do trúng đòn phục kích đầu trận.",
			"Hảo cảm với Tùng Đào Sơn tăng +8; manh mối 'Bản Nhạc Không Chữ' tiến sang Giai đoạn 3."
		],
		"mercy_info": {"mercy_pending": true, "mercy_target_id": "npc_luc_vo_tam", "mercy_target_name": "Lục Vô Tâm"}
	}


func _quests_offer_fixture() -> Dictionary:
	return {
		"active_cap": 3,
		"active": [],
		"board": [],
		"completed": [],
		"gain_total_w": 48.0,
		"gain_cap_w": 48.0,
		"can_gain_boon": false,
		"stories":
		[
			{
				"id": "st_inst_1",
				"story_id": "story_van_hac_unwritten_canon",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"last_event": "Hẻm Núi Tùng Đào",
				"budget_left": 540,
				"items_left": 2,
				"timeout_left": 18
			}
		],
		"offers":
		[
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
				"deadline": 24,
				"has_lasting_gain": true,
				"can_gain_boon": false,
				"source_fact":
				{
					"kind": "grudge",
					"text": "Lục Vô Tâm đánh úp đoàn hộ tống cổ phổ của Vạn Hác Tông tại Hắc Phong Cốc mùa Thu trước."
				},
				"stake_text": "Nếu cổ phổ lọt vào tay Lạc Hà Phái, đại trận hộ sơn của Vạn Hác Tông sẽ bị nhìn thấu.",
				"offer_text":
				[
					"Vi Thanh Âm khẩn khoản ủy thác ngươi lần theo dấu vết từ Hắc Phong Cốc, đoạt lại cổ phổ và đánh gục kẻ chủ mưu trước khi đại hội tông môn khai mở."
				],
				"budget":
				{
					"S_plan": 8,
					"B": 640,
					"stage_pays": [48, 48, 96, 448],
					"final_pay": 448,
					"cash_max": 128,
					"deliver_max": 320
				},
				"stage_1":
				{
					"kind": "visit",
					"title": "Dò hỏi chứng nhân tại bến Ngư Ca",
					"place_id": "p_nguca",
					"place_name": "Bến Ngư Ca",
					"window": 3,
					"description":
					"Gặp lão lái đò tại Bến Ngư Ca để xác định hướng rút lui của Lạc Hà Phái (không tốn lượt mùa)."
				},
				"later_stages":
				[
					{"stage": 2, "kind": "deliver", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"},
					{"stage": 3, "kind": "defeat", "place_id": "p_hacphong", "place_name": "Hắc Phong Cốc"},
					{"stage": 4, "kind": "event", "place_id": "p_vanhac", "place_name": "Vạn Hác Sơn"}
				],
				"outcomes":
				[
					{"on": "completed", "role": "offerer", "effect": "wealth", "amount": 240},
					{"on": "completed", "role": "adversary", "effect": "injury", "amount": 0.25},
					{"on": "completed", "role": "offerer_sect", "effect": "standing", "amount": 8},
					{"on": "failed", "role": "offerer_sect", "effect": "standing", "amount": -6}
				]
			}
		]
	}


func _quests_journal_fixture() -> Dictionary:
	return {
		"active_cap": 3,
		"gain_total_w": 16.0,
		"gain_cap_w": 48.0,
		"can_gain_boon": true,
		"completed": [],
		"active":
		[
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
				"current_stage":
				{
					"kind": "mission",
					"title": "Áp tiêu dược liệu vượt đèo sương",
					"place_id": "p_hacphong",
					"place_name": "Hắc Phong Cốc",
					"description":
					"Dành 1 mùa hộ tống đoàn xe linh thảo qua Hắc Phong Cốc (0 thu nhập nhiệm vụ ngoài ngân sách ủy thác)."
				},
				"later_stages":
				[
					{"stage": 3, "kind": "deliver", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"},
					{"stage": 4, "kind": "event", "place_id": "p_thanhvan", "place_name": "Thanh Vân Thành"}
				]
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
				"current_stage":
				{
					"kind": "deliver",
					"title": "Nộp mảnh trận bàn cho người thừa kế di sản",
					"place_id": "p_tungha",
					"place_name": "Tùng Hạ Thị",
					"description":
					"Chủ ủy thác đã qua đời. Hoàn thành vẫn nhận 50% phần chưa trả từ di sản, hoặc bỏ ủy thác không bị phạt."
				},
				"later_stages": []
			},
		],
		"offers":
		[
			{
				"id": "q_off_mini",
				"name": "Thu Thập Băng Tâm Thảo",
				"tier": "errand",
				"offer_kind": "person",
				"state": "offered",
				"offerer_name": "Mạc Quy Khư",
				"place_name": "Bắc Hàn Thị",
				"deadline": 10,
				"budget":
				{"B": 120, "stage_pays": [36, 84], "final_pay": 84, "cash_max": 24, "deliver_max": 60, "S_plan": 2},
				"stage_1":
				{
					"kind": "deliver",
					"title": "Giao 2 gốc Băng Tâm Thảo",
					"place_name": "Bắc Hàn Thị",
					"window": 2,
					"description": "Thu thập và giao nộp dược thảo băng hệ."
				},
				"later_stages": [],
				"outcomes": []
			}
		],
		"board":
		[
			{
				"id": "qb_1",
				"name": "Dọn Yêu Thú Quanh Mỏ Quặng",
				"tier": "errand",
				"offer_kind": "board",
				"offerer_name": "Bảng ủy thác Tùng Hạ",
				"place_name": "Tùng Hạ Thị",
				"deadline": 8,
				"budget":
				{"B": 110, "stage_pays": [33, 77], "final_pay": 77, "cash_max": 22, "deliver_max": 55, "S_plan": 2},
				"stage_1":
				{
					"kind": "defeat",
					"title": "Đuổi bầy Xích Hỏa Lang",
					"place_name": "Mỏ Xích Thạch",
					"window": 2,
					"description": "Đánh bại đầu đàn yêu thú."
				},
				"later_stages": [],
				"outcomes": []
			},
			{
				"id": "qb_2",
				"name": "Đưa Thư Tới Thanh Vân Sơn",
				"tier": "errand",
				"offer_kind": "board",
				"offerer_name": "Bảng ủy thác Tùng Hạ",
				"place_name": "Tùng Hạ Thị",
				"deadline": 10,
				"budget":
				{"B": 90, "stage_pays": [27, 63], "final_pay": 63, "cash_max": 18, "deliver_max": 45, "S_plan": 1},
				"stage_1":
				{
					"kind": "visit",
					"title": "Chuyển mật thư",
					"place_name": "Thanh Vân Sơn",
					"window": 2,
					"description": "Trao thư tận tay chấp sự."
				},
				"later_stages": [],
				"outcomes": []
			},
			{
				"id": "qb_3",
				"name": "Luyện Lô Tụ Khí Đan",
				"tier": "ordinary",
				"offer_kind": "board",
				"offerer_name": "Bảng ủy thác Tùng Hạ",
				"place_name": "Tùng Hạ Thị",
				"deadline": 14,
				"budget":
				{"B": 220, "stage_pays": [66, 154], "final_pay": 154, "cash_max": 44, "deliver_max": 110, "S_plan": 3},
				"stage_1":
				{
					"kind": "craft",
					"title": "Luyện chế Tụ Khí Đan mới",
					"place_name": "Tùng Hạ Thị",
					"window": 3,
					"description": "Luyện sau khi nhận phiếu."
				},
				"later_stages": [{"stage": 2, "kind": "deliver", "place_name": "Tùng Hạ Thị"}],
				"outcomes": []
			},
		],
		"stories":
		[
			{
				"id": "st_inst_1",
				"story_id": "story_van_hac_unwritten_canon",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"last_event": "Hẻm Núi Tùng Đào",
				"budget_left": 540,
				"items_left": 2,
				"timeout_left": 18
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
				"timeout_left": 14
			},
		]
	}


func _outliner_quests_fixture() -> Dictionary:
	return {
		"people":
		[
			{
				"id": "p_so",
				"name": "Sở Ngọc Hồ",
				"alive": true,
				"place": "Thanh Vân Thành",
				"travelling": false,
				"attitude": 42,
				"band": "warm",
				"realm": "Kết Đan Sơ Kỳ"
			}
		],
		"home": {"id": "p_home", "name": "Tùng Hạ Thị", "here": true, "seasons": 0.0},
		"seat": {},
		"event": {},
		"quests":
		[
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
				"tight_deadline_warn": true
			}
		],
		"stories":
		[
			{
				"id": "st_inst_1",
				"name": "Bản Nhạc Không Chữ",
				"stage": "s2_recital",
				"stage_label": "Giai đoạn 2 · Cổ cầm Tùng Đào",
				"budget_left": 540
			}
		]
	}


func _news_chronicle_fixture() -> Dictionary:
	return {
		"annals_uncovered":
		[
			{
				"id": "ev_hist_langdao_03",
				"year": 942,
				"season": 2,
				"type": "tale",
				"text":
				"Hơn ba trăm năm trước, bến Ngư Ca từng bị nội ứng Lãng Đạo Tông cấu kết cùng Lạc Hà Phái thu thuế ngầm suốt bảy mùa liền; sổ mật được giấu dưới cột đá bến cũ nay đã bị ngươi phanh phui trước tông môn.",
				"data":
				{
					"id": "N-lang_dao-03",
					"title": "Án Thuế Ngầm Bến Ngư Ca",
					"tier": "annal",
					"secret": false,
					"uncovered": true
				}
			}
		],
		"news":
		[
			{
				"id": "ev_news_1",
				"year": 1204,
				"season": 1,
				"type": "story",
				"text":
				"Sở Ngọc Hồ giao đấu bất phân thắng bại với trưởng lão Lạc Hà Phái tại Thanh Vân Thành để bảo vệ lô dược liệu mùa Hạ.",
				"data":
				{
					"newsworthy": true,
					"narration": "Tin tức lan khắp ba vùng lân cận; giá linh thảo tại Thanh Vân Thành tăng nhẹ."
				}
			},
			{
				"id": "ev_news_2",
				"year": 1204,
				"season": 0,
				"type": "story",
				"text":
				"Mạc Quy Khư xuất quan sớm tại Bắc Hàn Thị sau khi phát hiện dấu vết dị động ở cổ trận phía Bắc.",
				"data":
				{
					"newsworthy": false,
					"narration":
					"Người quen của bạn tại Bắc Hàn gửi lời nhắc hãy thận trọng nếu đi qua vùng băng nguyên."
				}
			},
			{
				"id": "ev_news_3",
				"year": 1203,
				"season": 3,
				"type": "story",
				"text":
				"Bí cảnh Thiết Mã Cảnh khép cửa sau kỳ mở ba năm; hai đệ tử Vạn Hác Tông mang được tàn phiến trận đồ trở về.",
				"data":
				{
					"newsworthy": true,
					"narration": "Đại hội luận kiếm mùa Xuân tới dự kiến thu hút đông đảo tu sĩ Trúc Cơ."
				}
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
	if _full.visible and not _full.is_exiting() and _full.current() == _succession_screen and _needs_succession():
		return
	_wiki_suspended_full = false
	if (
		_full.visible
		and not _full.is_exiting()
		and _full.current() is _RefiningWindow
		and (_full.current() as _RefiningWindow).return_to_target() == "abode"
	):
		(_full.current() as _RefiningWindow).return_to = "map"
		_open_full("abode")
		return
	_full.close_screen()
	_sync_succession_chrome(false)
	_set_zones_shown(true)
	_position_alert_row()
	_update_hint_banner_visibility()
	_layout_bottom_toolbar()
	_layout_bottom_toolbar.call_deferred()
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


func _world_key() -> String:
	if session == null:
		return ""
	return "%d:%s" % [GameQuery.world_seed(session), str(GameQuery.player(session).get("id", ""))]


func _refresh_outliner() -> void:
	if _busy() or _pins == null:
		return
	var compact: bool = get_viewport_rect().size.x < float(_wcfg.get("compact_width", 1500))
	_outliner.set_open(
		bool(_settings.value("outliner_open")) and not (compact and not _settings_touched("outliner_open"))
	)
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
			var inj: int = int(b.get("injured_seasons", 0))
			var loy: int = int(b.get("loyalty", 100))
			comp_rows.append(
				{
					"kind": "beast",
					"id": bid,
					"pin_id": bid,
					"name": str(b.get("name", bid)),
					"badge":
					(
						_t("ui.map.dead")
						if not bool(b.get("alive", true))
						else _t("ui.map.active" if bool(b.get("active_in_combat", false)) else "ui.map.benched")
					),
					"summary":
					(
						"%s · %s %d%s"
						% [
							str(b.get("realm_label", "")),
							_t("ui.map.loyalty"),
							loy,
							(" · " + _t("ui.map.injured_s", {"p0": inj})) if inj > 0 else ""
						]
					),
					"warn": inj > 0 or loy < 50 or not bool(b.get("alive", true))
				}
			)
	for raw_c in Array(bv.get("colonies", [])):
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		var cid: String = str(c.get("id", ""))
		var cpin: String = OutlinerPins.colony_pin_id(cid)
		if pin_list.has(cpin):
			var mode_s: String = str(c.get("mode", "active"))
			comp_rows.append(
				{
					"kind": "colony",
					"id": cid,
					"pin_id": cpin,
					"name": str(c.get("name", cid)),
					"badge": "×%d" % int(c.get("count", 0)),
					"summary": "%s · %s %d" % [mode_s.capitalize(), _t("ui.map.deploy"), int(c.get("deploy_count", 0))],
					"warn": bool(c.get("heirloom_locked", false)) or mode_s == "dormant"
				}
			)
	if not comp_rows.is_empty():
		ov["companions"] = comp_rows
		ov["people"] = Array(ov.get("people", [])).filter(
			func(p): return not (p is Dictionary and owned_beast_ids.has(str((p as Dictionary).get("id", ""))))
		)
	var ov_people: Array = Array(ov.get("people", []))
	if not ov_people.is_empty():
		for i in ov_people.size():
			if ov_people[i] is Dictionary:
				var pd: Dictionary = ov_people[i] as Dictionary
				var ppid: String = str(pd.get("id", ""))
				if ppid != "" and not pd.has("portrait"):
					if not _outliner_portrait_cache.has(ppid):
						var pv: Dictionary = GameQuery.person(session, ppid)
						_outliner_portrait_cache[ppid] = Dictionary(pv.get("portrait", {})).duplicate(true)
					var cached_p: Dictionary = Dictionary(_outliner_portrait_cache.get(ppid, {}))
					if not cached_p.is_empty():
						pd["portrait"] = cached_p
	_outliner.show_view(ov)
	_refresh_first_steps_card()
	_layout_right_rail.call_deferred()


# --- FP-36: Turn 1–12 Dismissible "First Steps" Early-Life Compass --------------------------------------------------


func _build_first_steps_card() -> PanelContainer:
	var card := _W.panel(null, _W.sb(Color("#2B1A10", 0.96), Illustrated.BRASS, 1, 4, 7.0, 5.0), "FirstStepsCard")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.visible = false
	var col := _W.vbox(card, 3, "FirstStepsCol", true)
	var hdr := _W.hbox(col, 4, "FirstStepsHeader", true)
	var star_tex: Texture2D = UiSymbols.tex("status_star")
	if star_tex != null:
		var sic := _W.tex_rect(hdr, star_tex, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FirstStepsIcon")
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _W.lbl(hdr, _t("ui.first_steps.title"), 12, Color("#F5DF9E"), false, &"RowLabel", "FirstStepsTitle")
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dismiss_btn := Button.new()
	dismiss_btn.name = "FirstStepsDismissBtn"
	dismiss_btn.text = "×"
	dismiss_btn.custom_minimum_size = Vector2(20, 20)
	dismiss_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_W.style_chrome_btn(dismiss_btn, Vector2(20, 20), false)
	TooltipLayer.set_tip(dismiss_btn, {"title": _t("ui.first_steps.title"), "summary": _t("ui.first_steps.dismiss_tip")})
	dismiss_btn.pressed.connect(
		func():
			_first_steps_dismissed = true
			_refresh_first_steps_card()
			_layout_right_rail.call_deferred()
	)
	hdr.add_child(dismiss_btn)
	_W.rule(col, Color(Illustrated.BRASS_DIM, 0.55), 1.0, "FirstStepsRule")
	var items_box := _W.vbox(col, 2, "FirstStepsItems", true)
	items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return card


func _mark_first_step_done(step_id: String) -> void:
	if step_id == "" or bool(_first_steps_done.get(step_id, false)):
		return
	_first_steps_done[step_id] = true
	_refresh_first_steps_card()


func _should_show_first_steps_card() -> bool:
	if _first_steps_card == null or session == null or _first_steps_dismissed:
		return false
	if _is_ended_playthrough() or _needs_succession():
		return false
	var lives_done: int = int(GameQuery.playthrough_meta(session).get("lives_completed", 0))
	if lives_done > 0:
		return false
	if _settings != null and not _settings.hints_enabled(lives_done):
		return false
	var clock_d: Dictionary = GameQuery.clock(session)
	var elapsed_s: int = int(clock_d.get("elapsed_seasons", 0))
	if elapsed_s >= 12:
		return false
	var done_count: int = 0
	for k in ["focus", "abode", "market", "practice"]:
		if bool(_first_steps_done.get(k, false)) or (k == "focus" and elapsed_s >= 1):
			done_count += 1
	return done_count < 4


func _refresh_first_steps_card() -> void:
	if _first_steps_card == null or not is_instance_valid(_first_steps_card):
		return
	var title_lbl: Label = _first_steps_card.find_child("FirstStepsTitle", true, false) as Label
	if title_lbl != null:
		title_lbl.text = _t("ui.first_steps.title")
	var dismiss_btn: Button = _first_steps_card.find_child("FirstStepsDismissBtn", true, false) as Button
	if dismiss_btn != null:
		TooltipLayer.set_tip(
			dismiss_btn, {"title": _t("ui.first_steps.title"), "summary": _t("ui.first_steps.dismiss_tip")}
		)
	var show_now: bool = _should_show_first_steps_card()
	_first_steps_card.visible = show_now
	if not show_now:
		return
	var items_box: VBoxContainer = _first_steps_card.find_child("FirstStepsItems", true, false) as VBoxContainer
	if items_box == null:
		return
	_W.clear(items_box)
	var elapsed_s: int = int(GameQuery.clock(session).get("elapsed_seasons", 0)) if session != null else 0
	var steps := [
		["focus", "ui.first_steps.step_focus", "ui.first_steps.step_focus_tip", bool(_first_steps_done.get("focus", false)) or elapsed_s >= 1],
		["abode", "ui.first_steps.step_abode", "ui.first_steps.step_abode_tip", bool(_first_steps_done.get("abode", false))],
		["market", "ui.first_steps.step_market", "ui.first_steps.step_market_tip", bool(_first_steps_done.get("market", false))],
		["practice", "ui.first_steps.step_practice", "ui.first_steps.step_practice_tip", bool(_first_steps_done.get("practice", false))],
	]
	for s in steps:
		var sid: String = str(s[0])
		var lbl_txt: String = _t(str(s[1]))
		var tip_txt: String = _t(str(s[2]))
		var is_done: bool = bool(s[3])
		var mark: String = "✓ " if is_done else "○ "
		var b := Button.new()
		b.name = "FirstStepsItem_" + sid
		b.text = mark + lbl_txt
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size = Vector2(0, 24)
		var fg: Color = RosewoodTheme.semantic_good_wood() if is_done else Color("#F2E5C8")
		var bg: Color = Color("#1F150E", 0.72) if is_done else Color("#24150E", 0.90)
		var bd: Color = Color(RosewoodTheme.semantic_good_bar(), 0.75) if is_done else Color("#8C6A36", 0.85)
		var sb := _W.sb(bg, bd, 1, 3, 6.0, 2.0)
		var hov := _W.sb_dup(sb, bg.lightened(0.12), Illustrated.BRASS)
		_W.apply_btn_styles(b, sb, hov, _W.sb_dup(sb, bg.darkened(0.10)), null, false, {"c": fg, "h": Color("#FFF5DC"), "f": Color("#FFF5DC"), "p": fg})
		b.add_theme_font_size_override(&"font_size", 12)
		TooltipLayer.set_tip(b, {"title": lbl_txt, "summary": tip_txt})
		b.pressed.connect(_on_first_step_clicked.bind(sid))
		items_box.add_child(b)


func _on_first_step_clicked(step_id: String) -> void:
	if _busy() or session == null:
		return
	match step_id:
		"focus":
			_open_comparison(
				turn.focus if turn != null else TurnController.FOCUS_CULTIVATE,
				turn.destination_id if turn != null else ""
			)
		"abode":
			_open_full("abode")
		"market":
			var here_id: String = _here_id()
			var rec: Dictionary = GameQuery.place(session, here_id) if here_id != "" else {}
			if bool(rec.get("market", false)):
				_open_market(here_id)
			else:
				_toggle_places(_places_button)
		"practice":
			var here_p: Array = GameQuery.people_at(session, _here_id())
			var first_npc: String = ""
			for i in range(here_p.size() - 1, -1, -1):
				var raw_p: Variant = here_p[i]
				if raw_p is Dictionary and str((raw_p as Dictionary).get("id", "")) != "":
					first_npc = str((raw_p as Dictionary).get("id", ""))
					break
			if first_npc != "":
				_open_practice_fight(first_npc)
			else:
				_mark_first_step_done("practice")
				_open_window("character", "", "combat", _end_turn)


func _settings_touched(key: String) -> bool:
	return _settings != null and _settings.is_stored(key)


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
	var opener_ctl: Control = get_viewport().gui_get_focus_owner()
	_mat_picker.call(
		"open_picker",
		data,
		{
			"title":
			_t(
				(
					"ui.map.advance_spirit_beast_realm"
					if target_kind == "beast"
					else "ui.map.devouring_evolution_insect_colony"
				)
			),
			"subtitle": _t("ui.map.select_eligible_materials_spends_1_season")
		},
		opener_ctl if opener_ctl != null else _end_turn
	)
	_process_dim()


func _on_material_picker_committed(target_kind: String, target_id: String, material_selection: Array) -> void:
	_process_dim()
	_on_window_action(
		"beasts", "advance_beast" if target_kind == "beast" else "evolve_swarm", [target_id, material_selection]
	)


func _on_material_picker_cancelled() -> void:
	_process_dim()


func _on_beasts_natal_decision_requested(spec: Dictionary) -> void:
	if _z7_modal_holder == null:
		return
	_close_z7_companion_modals()
	_z7_modal_opener = get_viewport().gui_get_focus_owner()
	_z7_modal_holder.add_child(
		_BeastsWindow.build_natal_decision_modal(
			spec,
			func(action: String, args: Array) -> void:
				_close_z7_companion_modals()
				_on_window_action("beasts", action, args),
			_close_z7_companion_modals,
			_loc()
		)
	)
	_z7_modal_holder.visible = true
	_process_dim()


func _close_z7_companion_modals() -> void:
	if _preflight_guard_panel != null and is_instance_valid(_preflight_guard_panel):
		dismiss_preflight_warning(true)
	if _mat_picker != null and _mat_picker.visible:
		_mat_picker.call("close_picker")
	if _z7_modal_holder != null:
		_W.clear(_z7_modal_holder)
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
	var econ: Dictionary = Dictionary(
		(gd.file("creatures_linh_thu") if (gd != null and gd.registry.has_file("creatures_linh_thu")) else {}).get(
			"economy", {}
		)
	)
	var price_lt: int = int(
		roundf(float(int(econ.get("starter_base_value_lt", 120))) * float(econ.get("sect_hall_price_mult", 1.2)))
	)
	var snap: Dictionary = StateSnapshot.take(session)
	return {
		"min_standing": int(econ.get("sect_hall_min_standing", 10)),
		"standing":
		int(Dictionary(sv.get("you", {})).get("standing", Dictionary(sv.get("join", {})).get("standing", 0))),
		"bought": Array(snap.get("sect_beast_hall_bought", [])).has(str(sc_d.get("id", ""))),
		"price_lt": price_lt,
		"stones": float(snap.get("linh_thach", 0.0)),
		"offers":
		[
			{
				"kind": "beast_egg",
				"name": _t("ui.map.starter_spirit_beast_egg_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_beast_egg_hatch_in_inventory_1")
			},
			{
				"kind": "insect_brood",
				"name": _t("ui.map.starter_spirit_insect_brood_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_insect_brood_hatch_in_inventor")
			},
		]
	}


func _on_outliner_place(id: String) -> void:
	var p: Dictionary = GameQuery.place(session, id)
	if p.has("tile"):
		_map.centre_on(Vector2i(int(p.tile[0]), int(p.tile[1])))
	_open_place_details(id)


func _next_tree_step() -> void:
	if not _tree_queue.is_empty() and not _busy():
		_on_window_action("dao_do", "tree_step", [int(_tree_queue.pop_front())])


func _set_zones_shown(on: bool) -> void:
	for z in _zones:
		if z == _outliner_plate and z is Control:
			(z as Control).visible = on and (not _rail_compact or _outliner.is_open())
		elif z == _music_player:
			_music_player.visible = true
			if not on:
				_music_player.set_volume_open(false)
		elif z != _z1 and z is Control:
			(z as Control).visible = on
	if _turn_note_panel != null and is_instance_valid(_turn_note_panel):
		_turn_note_panel.visible = on and _turn_note.text != ""
	var note: Node = get_node_or_null("GreyboxNote")
	if note is Control:
		(note as Control).visible = on and _show_dev_hud() and (note as Label).text != ""
	_mode_legend.visible = on and (
		_active_map_mode == "development"
		or _active_map_mode == "goods"
		or MapView.is_strategic_lens(_active_map_mode)
	)
	if _gp_banner != null and is_instance_valid(_gp_banner):
		_gp_banner.visible = on and not _gp_banner_active.is_empty()


func _refresh_guidance_hud(snap: Dictionary, is_locale_rebuild: bool = false) -> void:
	if session == null or _busy():
		return
	var raw_alerts: Array = Advisor.alerts(session)
	if not _is_ended_playthrough() and not _needs_succession():
		var pin_chk: Dictionary = GameQuery.is_pinnacle_ascension_ready(session)
		var req_lv: int = int(pin_chk.get("required_level", 110))
		if (
			bool(pin_chk.get("ready", false))
			and bool(pin_chk.get("can_open", true))
			and not raw_alerts.any(func(a): return a is Dictionary and str((a as Dictionary).get("id", "")) == "ascension_pinnacle")
		):
			raw_alerts.append(
				{
					"id": "ascension_pinnacle",
					"kind": "tribulation",
					"group": "opportunity",
					"title": _tf("ui.trib.ascension_alert_title", "Lv {req} Ascension Ritual", {"req": req_lv}),
					"summary": _tf(
						"ui.trib.ascension_alert_summary",
						"Open the Ascension Crucible to Attempt Ascension or choose Peaceful Retirement."
					),
					"target_window": "tribulation",
					"target_subject": TribulationScreen.MODE_ASCENSION,
					"escalate_seasons": 0,
				}
			)
	if not _gp_session_alerts.is_empty():
		_refresh_gp_alerts_locale()
		var gp_warns: Array = []
		var gp_opps: Array = []
		for g_al in _gp_session_alerts:
			var gcopy: Dictionary = (g_al as Dictionary).duplicate(true)
			(gp_warns if str(gcopy.get("group", "opportunity")) == "warning" else gp_opps).append(gcopy)
		var merged_alerts: Array = []
		var inserted_warns: bool = false
		for raw_a in raw_alerts:
			if (
				raw_a is Dictionary
				and str((raw_a as Dictionary).get("group", "opportunity")) == "opportunity"
				and not inserted_warns
			):
				merged_alerts.append_array(gp_warns)
				inserted_warns = true
			merged_alerts.append(raw_a)
		if not inserted_warns:
			merged_alerts.append_array(gp_warns)
		merged_alerts.append_array(gp_opps)
		raw_alerts = merged_alerts
	_last_alerts = raw_alerts.duplicate(true)
	var reminders: Array = []
	for raw_a in raw_alerts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		if (
			str(a.get("group", "opportunity")) != "blocking"
			and not bool(_snoozed_alert_ids.get(str(a.get("id", "")), false))
			and not bool(_muted_alert_kinds.get(str(a.get("kind", "")), false))
			and int(a.get("escalate_seasons", 0)) == 0
		):
			reminders.append(a)
	var vw: float = get_viewport_rect().size.x
	var rail_right_guard: float = 84.0 if _rail_compact else 244.0
	var cart_x: float = _cartouche.get_global_rect().position.x if _cartouche.is_inside_tree() else 0.0
	var avail_w: float = maxf(
		180.0, minf(cart_x if cart_x > 120.0 else (vw - rail_right_guard), vw - rail_right_guard) - 120.0
	)
	_alert_row.show_alerts(raw_alerts, _is_compact(), avail_w, _snoozed_alert_ids, _muted_alert_kinds)
	_position_alert_row()
	if turn != null:
		turn.reminder_alerts = reminders
		_evaluate_check_focus_escalation(snap, raw_alerts)
	_refresh_onboarding_hint(is_locale_rebuild)


func _position_alert_row() -> void:
	if not is_inside_tree():
		return
	if _full != null:
		_full.offset_top = BAR_TOP + _bar_h + 20.0
	if not _alert_row.has_alerts():
		_alert_row.visible = false
		return
	var occluded: bool = (
		(_menu != null and _menu.visible)
		or (_centre != null and _centre.visible)
		or (_full != null and _full.visible and not _full.is_exiting())
		or (_perk_picker != null and _perk_picker.visible)
		or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		or (_fight != null and _fight.visible)
		or (_mat_picker != null and _mat_picker.visible)
		or (_z7_modal_holder != null and _z7_modal_holder.visible)
		or (_comparison != null and _comparison.visible)
		or (_dim != null and _dim.visible)
	)
	if occluded:
		_alert_row.visible = false
		return
	var vw: float = get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var right_dock_x: float = vw - (128.0 if _rail_compact else 244.0)
	if _z2_box != null and _z2_box.visible and _z2_box.size.x > 0.0:
		right_dock_x = minf(right_dock_x, _z2_box.get_global_rect().position.x)
	var limit: float = right_dock_x - 8.0
	if _cartouche != null and _cartouche.is_inside_tree() and _cartouche.size.x > 0.0:
		limit = minf(limit, _cartouche.get_global_rect().position.x - 8.0)
	if _music_player != null and _music_player.visible and _music_player.size.x > 0.0:
		if not _music_player.is_topbar_docked() or _music_player.is_volume_open():
			limit = minf(limit, _music_player.get_global_rect().position.x - 8.0)

	var left_min: float = 16.0
	var left_panel_open: bool = false
	for lp_raw in [_win, _panel, _places]:
		var lp: Control = lp_raw as Control
		if lp != null and lp.visible and not (lp == _win and _win.is_exiting()):
			var lp_right: float = maxf(lp.get_global_rect().end.x, vw * lp.anchor_right + lp.offset_right)
			if lp_right > 16.0:
				left_min = maxf(left_min, lp_right + 12.0)
				left_panel_open = true

	if left_panel_open:
		var lane_w: float = limit - left_min
		if lane_w < 160.0:
			_alert_row.visible = false
			return
		_alert_row.visible = true
		_alert_row.reset_size()
		var w_lane: float = maxf(_alert_row.size.x, _alert_row.get_combined_minimum_size().x)
		if w_lane > lane_w:
			_alert_row.visible = false
			return
		var target_left: float = left_min + (lane_w - w_lane) * 0.5
		_alert_row.offset_left = target_left - vw * 0.5
		_alert_row.offset_right = target_left + w_lane - vw * 0.5
		_alert_row.offset_top = BAR_TOP + _bar_h + float(_cfg.get("alert_row_gap", 6))
		_alert_row.z_index = 35
		return

	_alert_row.visible = true
	_alert_row.reset_size()
	var w: float = maxf(_alert_row.size.x, _alert_row.get_combined_minimum_size().x)
	var centered_left: float = clampf((vw - w) * 0.5, 16.0, maxf(16.0, limit - w))
	_alert_row.offset_left = centered_left - vw * 0.5
	_alert_row.offset_right = centered_left + w - vw * 0.5
	_alert_row.offset_top = BAR_TOP + _bar_h + float(_cfg.get("alert_row_gap", 6))
	_alert_row.z_index = 35


func _evaluate_check_focus_escalation(snap: Dictionary, alerts_list: Array) -> void:
	if turn == null or session == null:
		return
	turn.check_focus_reason = ""
	turn.check_focus_alert_id = ""
	if _is_ended_playthrough() or session.has_pending_event() or session.has_pending_mercy():
		return
	var esc: Array = Advisor.escalated_alerts(alerts_list, _ignored_alert_seasons, _muted_alert_kinds)
	if not esc.is_empty():
		var top: Dictionary = esc[0] as Dictionary
		turn.check_focus_alert_id = str(top.get("id", ""))
		turn.check_focus_reason = str(top.get("summary", _t("ui.map.urgent_alert")))
		return
	var at_bn: bool = bool(GameQuery.resources(session).get("held", false))
	if at_bn and not _once_per_bottleneck and not bool(_muted_alert_kinds.get("breakthrough", false)):
		turn.check_focus_alert_id = "bottleneck"
		turn.check_focus_reason = _t("ui.map.cultivation_bottleneck_reached")
		return
	if not at_bn:
		_once_per_bottleneck = false
	var adv_cfg: Dictionary = (
		gd.file("session_advisor")
		if (gd != null and gd.registry != null and gd.registry.has_file("session_advisor"))
		else {}
	)
	var life_sev: String = lifespan_severity_for(
		float(snap.get("age", 0.0)), float(snap.get("lifespan", 100.0)), adv_cfg
	)
	if life_sev != "none" and not _once_per_lifespan and not bool(_muted_alert_kinds.get("lifespan", false)):
		turn.check_focus_alert_id = "lifespan"
		turn.check_focus_reason = _t("ui.map.little_lifespan_left")
		return
	if life_sev == "none":
		_once_per_lifespan = false
	var focus_key: String = _focus_preview_name(turn.focus)
	if focus_key != "":
		var cur_band: String = str(
			(
				Dictionary(
					(
						Dictionary(
							GameQuery.focus_previews(session, {"travel_dest_id": turn.destination_id}).get(
								"focuses", {}
							)
						)
						. get(focus_key, {})
					)
				)
				. get("risk_band", "")
			)
		)
		if cur_band != "":
			var prev_band: String = str(_focus_baselines.get(focus_key, ""))
			if prev_band == "":
				_focus_baselines[focus_key] = cur_band
			elif _risk_band_rank(cur_band) > _risk_band_rank(prev_band):
				turn.check_focus_alert_id = "risk:" + focus_key
				turn.check_focus_reason = _t("ui.map.risk_rose_to", {"p0": focus_key, "p1": cur_band.replace("_", " ")})


static func _focus_preview_name(focus_id: String) -> String:
	return (
		{
			TurnController.FOCUS_CULTIVATE: "Cultivate",
			TurnController.FOCUS_EXPLORE: "Explore",
			TurnController.FOCUS_MISSION: "Mission",
			TurnController.FOCUS_TRAVEL: "Travel",
			TurnController.FOCUS_CLOSED_DOOR: "ClosedDoor",
			TurnController.FOCUS_RETREAT_UNTIL_RIPE: "RetreatUntilRipe"
		}
		. get(focus_id, "")
	)


static func _risk_band_rank(band: String) -> int:
	return int(
		{"low": 1, "mild": 1, "medium": 2, "contested": 2, "high": 3, "dangerous": 3, "can_kill": 4, "deadly": 4}.get(
			band.strip_edges().to_lower(), 0
		)
	)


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
		var cur_band: String = str(
			(
				Dictionary(
					(
						Dictionary(
							GameQuery.focus_previews(session, {"travel_dest_id": turn.destination_id}).get(
								"focuses", {}
							)
						)
						. get(fk, {})
					)
				)
				. get("risk_band", "")
			)
		)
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
		"tribulation", "dao_do", "talismans", "refining", "auction":
			_open_full(tw, subj)
		"abode", "field", "alchemy":
			_open_full("abode", subj)
		"great_project":
			var gp_ev: Dictionary = Dictionary(alert.get("gp_event", {}))
			jump_to_great_project(gp_ev if not gp_ev.is_empty() else {"place_id": subj})
		"character", "inventory", "relationships", "rankings", "sect", "quests", "news", "beasts", "market", "barter", "codex", "wiki", "economy":
			_open_window(tw, "", subj, _end_turn)
		_:
			_open_comparison(
				turn.focus if turn != null else TurnController.FOCUS_CULTIVATE,
				turn.destination_id if turn != null else ""
			)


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


func _abode_active_section() -> String:
	if _abode_screen == null or not is_instance_valid(_abode_screen):
		return "home"
	var jbtns: Variant = _abode_screen.get("_jump_buttons")
	if jbtns is Dictionary:
		for k in (jbtns as Dictionary):
			var b: Variant = (jbtns as Dictionary)[k]
			if b is Button and is_instance_valid(b) and (b as Button).button_pressed:
				return str(k)
	return "home"


func _is_post_fight_autopsy_open() -> bool:
	return _fight != null and _fight.visible and _fight.ended() and not _fight.is_fight_prep_open()


func _build_hint_ui_context() -> Dictionary:
	var full_active: bool = _full != null and _full.visible and not _full.is_exiting()
	var win_active: bool = _win != null and _win.visible and not _win.is_exiting()
	var open_scr: String = (
		str(_full.current().kind())
		if (full_active and _full.current() != null)
		else (_win.current_kind() if win_active else "")
	)
	var abode_sec: String = _abode_active_section() if open_scr == "abode" else ""
	var on_map: bool = not full_active and not win_active and (_fight == null or not _fight.visible)
	var war_room_now: bool = _fight != null and _fight.visible and _fight.is_fight_prep_open()
	var autopsy_now: bool = _is_post_fight_autopsy_open()
	var lenses_avail: bool = on_map and not _mode_buttons.is_empty()
	var seclusion_open: bool = (
		(_comparison != null and _comparison.visible)
		or (_multi_strip != null and _multi_strip.visible)
	)
	var p_time_used: float = (
		float(GameQuery.player(session).get("season_time_used", 0.0)) if session != null else 0.0
	)
	var partial_used: bool = p_time_used > 1e-6 and p_time_used < 1.0
	var field_open: bool = open_scr == "abode" and abode_sec == "field"
	var herb_fit_low: bool = field_open
	if field_open and session != null:
		var ab_view: Dictionary = GameQuery.abode(session)
		var planted_plots: Array = Array(ab_view.get("plots", []))
		if not planted_plots.is_empty():
			var any_low: bool = false
			for raw_pl in planted_plots:
				if raw_pl is Dictionary and (raw_pl as Dictionary).has("fit"):
					if float((raw_pl as Dictionary).get("fit", 1.0)) < 0.85:
						any_low = true
						break
			herb_fit_low = any_low or planted_plots.all(func(x): return x is Dictionary and not (x as Dictionary).has("fit"))
	return {
		# FP-18: show hint_tooltip_pin strictly while a tooltip is actively open (never latch over Turn-1 Focus hint).
		"tooltip_open": _tips != null and _tips.is_open() and not _tooltip_locked_once,
		"on_map_screen": on_map,
		"focus_taken": _seen_index > 0,
		"open_screen": open_scr,
		# FP-18: gate field/alchemy hint strictly on Abode's field or alchemy section so hint_first_abode is never shadowed.
		"field_or_alchemy_open": open_scr == "abode" and abode_sec in ["field", "alchemy"],
		"foreseen_fight_open":
		(_centre.visible and _centre.showing_event) or war_room_now,
		"market_open": open_scr == "market" or open_scr == "auction",
		"abode_open": open_scr == "abode",
		# Swarm P1-11: emit all Wave AC UI-context flags.
		"war_room_open": war_room_now,
		"fight_prep_open": war_room_now,
		"autopsy_open": autopsy_now,
		"post_fight_open": autopsy_now,
		"map_lenses_available": lenses_avail,
		"map_lens_bar_visible": lenses_avail,
		"map_lens": _active_map_mode,
		"seclusion_panel_open": seclusion_open,
		"seclusion_setup_open": seclusion_open,
		"partial_season_used": partial_used,
		"abode_herb_fit_low": herb_fit_low,
		"herb_fit_visible": field_open,
	}


const _HINT_ALLOWED_FULL_SCREENS := ["abode", "dao_do", "refining", "talismans"]
const _HINT_COMPACT_HEIGHT := 760.0


func _is_compact_height() -> bool:
	if not is_inside_tree():
		return false
	var vh: float = get_viewport_rect().size.y
	return vh > 0.0 and vh <= _HINT_COMPACT_HEIGHT


func _is_hint_banner_suppressed(hint_id: String = "") -> bool:
	if _fight != null and _fight.visible and not _fight.is_fight_prep_open():
		var autopsy_exempt: bool = (
			_fight.ended() and (hint_id == "" or hint_id == "hint_post_fight_autopsy")
		)
		if not autopsy_exempt:
			return true
	if _full != null and _full.visible:
		var fk: String = _full.current().kind() if _full.current() != null else ""
		if not _HINT_ALLOWED_FULL_SCREENS.has(fk):
			return true
	if _menu != null and _menu.visible:
		return true
	if _centre != null and _centre.visible:
		return true
	if _perk_picker != null and _perk_picker.visible:
		return true
	if _way_glimpse_modal != null and _way_glimpse_modal.visible:
		return true
	if _mat_picker != null and _mat_picker.visible:
		return true
	if _comparison != null and _comparison.visible:
		var seclusion_hint_exempt: bool = hint_id == "" or hint_id == "hint_seclusion_wake_toggles"
		if not seclusion_hint_exempt:
			return true
	if _z7_modal_holder != null and _z7_modal_holder.visible:
		return true
	if _dim != null and _dim.visible:
		var dim_comparison_only: bool = (
			_comparison != null
			and _comparison.visible
			and (hint_id == "" or hint_id == "hint_seclusion_wake_toggles")
		)
		if not dim_comparison_only:
			return true
	if _win != null and _win.visible and not _win.is_exiting():
		# FP-18: compact 720p docking keeps Market & other Z6 hints visible below Z6 (-134); suppress only Auction/Wiki.
		if _win.current_kind() in ["auction", "wiki"]:
			return true
	return false


func _active_full_screen_kind() -> String:
	if _full != null and is_instance_valid(_full) and _full.visible and not _full.is_exiting() and _full.current() != null:
		return str(_full.current().kind())
	return ""


## Filters contextual onboarding hints while an allowed workbench full screen is open so global hints
## (e.g. Đạo Đồ points, bottleneck, market/auction) never intrude on an unrelated workbench.
func _is_hint_relevant_to_full_screen(full_kind: String, hint_id: String, tips_open: bool = false) -> bool:
	if full_kind == "":
		return true
	if hint_id == "":
		return false
	if hint_id == "hint_tooltip_pin":
		return tips_open
	match full_kind:
		"abode":
			return (
				hint_id == "hint_first_abode"
				or hint_id.begins_with("hint_first_abode_")
				or hint_id.begins_with("hint_abode_")
				or hint_id == "hint_first_plant_brew"
				or hint_id.begins_with("hint_plant_")
				or hint_id.begins_with("hint_field")
				or hint_id.begins_with("hint_alchemy")
			)
		"dao_do":
			# Never show "Open Đạo Đồ (D)" (`hint_first_dao_do_point`) while already inside Đạo Đồ; allow internal hints only.
			return hint_id != "hint_first_dao_do_point" and hint_id.begins_with("hint_dao_do_")
		"refining":
			return hint_id.begins_with("hint_refining") or hint_id.begins_with("hint_first_refining")
		"talismans":
			return hint_id.begins_with("hint_talisman") or hint_id.begins_with("hint_first_talisman")
	return false


func _update_hint_banner_visibility() -> void:
	if _hint_banner == null or not is_instance_valid(_hint_banner):
		return
	var cur_hid: String = _hint_banner.current_hint_id()
	var has_hint: bool = cur_hid != ""
	var fk: String = _active_full_screen_kind()
	var tips_open: bool = _tips != null and _tips.is_open()
	var relevant: bool = fk == "" or _is_hint_relevant_to_full_screen(fk, cur_hid, tips_open)
	var should_show: bool = has_hint and relevant and not _is_hint_banner_suppressed(cur_hid)
	if _hint_banner.visible != should_show:
		_hint_banner.visible = should_show
		if should_show and is_inside_tree():
			_layout_bottom_toolbar.call_deferred()


func _refresh_onboarding_hint(is_locale_rebuild: bool = false) -> void:
	if session == null or _busy() or _settings == null:
		_hint_banner.clear_hint()
		_layout_bottom_toolbar.call_deferred()
		return
	if _is_hint_banner_suppressed():
		_update_hint_banner_visibility()
		_layout_bottom_toolbar.call_deferred()
		return
	var tips_open: bool = _tips != null and _tips.is_open()
	var fk: String = _active_full_screen_kind()
	var autopsy_only: bool = _is_post_fight_autopsy_open()
	var comparison_only: bool = _comparison != null and _comparison.visible
	var lives_done: int = int(GameQuery.playthrough_meta(session).get("lives_completed", 0))
	var max_shows: int = int(_cfg.get("hint_max_shows", 3))
	var chosen: Dictionary = {}
	for raw_h in Advisor.active_onboarding_hints(session, _build_hint_ui_context()):
		if not (raw_h is Dictionary):
			continue
		var hid: String = str((raw_h as Dictionary).get("id", ""))
		if autopsy_only and hid != "hint_post_fight_autopsy":
			continue
		if comparison_only and hid != "hint_seclusion_wake_toggles":
			continue
		# Exempt hint_tooltip_pin while a tooltip is open so the pin hint teaches pinning right on hover (MP-12).
		if tips_open and hid != "hint_tooltip_pin":
			continue
		if fk != "" and not _is_hint_relevant_to_full_screen(fk, hid, tips_open):
			continue
		if _settings.should_show_hint(hid, lives_done, true, max_shows):
			chosen = raw_h as Dictionary
			break
	if chosen.is_empty():
		_hint_banner.clear_hint()
	else:
		_settings.increment_hint_shown(
			str(chosen.get("id", "")), int(GameQuery.clock(session).get("index", 0)), _screen_open_id, is_locale_rebuild
		)
		_hint_banner.show_hint(chosen)
	_update_hint_banner_visibility()
	_layout_bottom_toolbar.call_deferred()


func _on_hint_dismissed(hint_id: String) -> void:
	if _settings != null and hint_id != "":
		_settings.dismiss_hint(hint_id)
	_refresh_onboarding_hint()


func _on_tooltip_opened(_source_id: String, _content: Dictionary) -> void:
	_tooltip_opened_once = true
	_was_tips_open_for_hint = _tips != null and _tips.is_open()
	if not _tooltip_locked_once and session != null and not _busy():
		_refresh_onboarding_hint()


func _on_tooltip_locked(_level_count: int) -> void:
	if not _tooltip_locked_once:
		_tooltip_locked_once = true
		if _settings != null:
			_settings.dismiss_hint("hint_tooltip_pin")
		if session != null and not _busy():
			_refresh_onboarding_hint()


func _evaluate_manual_sow(plot_idx: int, herb_or_item_id: String) -> Dictionary:
	return (
		{"ok": false, "downgrade": false, "warning": ""}
		if (session == null or _busy())
		else Advisor.evaluate_manual_sow(session, plot_idx, herb_or_item_id)
	)


func _apply_guidance_event_card(ev: Dictionary, odds: Array) -> void:
	var choices: Array = Array(ev.get("choices", []))
	var has_foreseen_fight: bool = false
	var first_foreseen_idx: int = -1
	for i in choices.size():
		var od: Dictionary = odds[i] as Dictionary if (i < odds.size() and odds[i] is Dictionary) else {}
		if bool(od.get("locked", false)) or (choices[i] is Dictionary and bool((choices[i] as Dictionary).get("locked", false))):
			continue
		if not bool(od.get("has_fight", false)):
			continue
		var fo: Dictionary = Dictionary(od.get("fight_odds", {}))
		if fo.is_empty():
			continue
		var card: Node = _centre.find_child("ChoiceCard_%d" % i, true, false)
		var badge: Control = _centre.find_child("OddsBadge_%d" % i, true, false) as Control
		var mode: String = str(fo.get("mode", "")).strip_edges().to_lower()
		var sit: String = str(fo.get("situation", "")).strip_edges().to_lower()
		var is_qual: bool = (
			(mode == "qualitative_band") or (sit in ["ambush", "blind"]) or (float(fo.get("chance", 0.0)) < 0.0)
		)
		if badge != null:
			badge.visible = false
		if card == null:
			continue
		var card_host: Control = (
			card.get_child(0) as Control
			if (card.get_child_count() > 0 and card.get_child(0) is Control)
			else (card as Control)
		)
		if card_host == null:
			continue
		var old_row: Node = card_host.get_node_or_null("GuidanceBadgeRow_%d" % i)
		if old_row != null:
			card_host.remove_child(old_row)
			old_row.queue_free()
		var brow := _W.hflow(card_host, 6, 4, "GuidanceBadgeRow_%d" % i)
		var pill_bg: Color
		var pill_bd: Color
		var pill_fg: Color
		var pill_txt: String
		var pill_tip: Dictionary
		if is_qual:
			var qfmt: Dictionary = HudReadouts.format_qualitative_band(fo, _loc())
			pill_bg = Color("#241912")
			pill_bd = Color("#D8A657")
			pill_fg = Color("#F4EEDB")
			pill_txt = str(qfmt.get("pill_text", "◆ Even · Ambush"))
			pill_tip = {
				"title": _t("ui.fight.encounter_estimate", {"p0": str(qfmt.get("band_display", "◆ Even"))}),
				"fact": _t("ui.map.qualitative_band_only", {"p0": str(qfmt.get("sit_word", "Ambush"))}),
				"summary": _t("ui.map.surprised_encounters_show_a_qualitative_band"),
				"lines": Array(qfmt.get("tooltip_lines", []))
			}
		else:
			has_foreseen_fight = true
			if first_foreseen_idx < 0:
				first_foreseen_idx = i
			var ffmt: Dictionary = HudReadouts.format_foreseen_odds(fo, _loc())
			pill_bg = Color("#2A1F12")
			pill_bd = Color("#E3B860")
			pill_fg = Color("#F4E5C0")
			pill_txt = "%s · %s" % [str(ffmt.get("pill_text", "◆ 50% · Foreseen")), str(ffmt.get("fact_text", ""))]
			pill_tip = {
				"title": _t("ui.fight.foreseen_fight_odds", {"p0": str(ffmt.get("text", "50%"))}),
				"fact": str(ffmt.get("fact_text", "")),
				"summary": _t("ui.map.simulated_trial_fights_using_your_foreseen_l"),
				"lines": Array(ffmt.get("tooltip_lines", []))
			}
		var main_pill := _W.panel(brow, _W.sb(pill_bg, pill_bd, 1, 3, 8.0, 3.0), "GuidanceOddsPill_%d" % i)
		main_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_W.lbl(main_pill, pill_txt, 12, pill_fg, false, &"", "GuidanceOddsLabel_%d" % i)
		TooltipLayer.set_tip(main_pill, pill_tip)
		if bool(fo.get("alarm_stepped", false)):
			var ab := _W.panel(
				brow, _W.sb(Color("#1A2D26"), Color("#6EC29C"), 1, 3, 7.0, 3.0), "AlarmSteppedBadge_%d" % i
			)
			ab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_W.lbl(ab, _t("ui.fight.alarm_array_stepped_up"), 12, Color("#CFEFE0"))
			TooltipLayer.set_tip(
				ab,
				{
					"title": _t("ui.fight.alarm_array_step_up"),
					"fact": _t("ui.fight.encounter_readiness_upgraded"),
					"summary": _t("ui.fight.your_alarm_array_warned_you_in_time_stepping")
				}
			)
		if bool(fo.get("enemy_talisman_caution", false)):
			var wc := _W.panel(brow, _W.sb(Color("#3A2414"), Color("#E8A444"), 1, 3, 7.0, 3.0), "W6CautionChip_%d" % i)
			wc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_W.lbl(wc, _t("ui.fight.talisman_caution"), 12, Color("#FFE4B5"), false, &"", "W6CautionLabel_%d" % i)
			TooltipLayer.set_tip(
				wc,
				{
					"title": _t("ui.fight.combat_talisman_caution"),
					"fact": _t("ui.fight.non_spoiler_warning"),
					"summary": _t("ui.map.this_opponent_may_carry_combat_talismans_or")
				}
			)
	_clear_event_prep_override_bar()
	if has_foreseen_fight and first_foreseen_idx >= 0:
		var host: Control = _centre.get_node_or_null("VBoxContainer") as Control
		if host == null and _centre.get_child_count() > 0 and _centre.get_child(0) is Control:
			host = _centre.get_child(0) as Control
		if host != null:
			var brow := _W.panel_hbox(
				host, Illustrated.box(Color("#E8DEC4"), Color("#9E7F45"), 1, 6.0, 2), 8, "EventPrepOverrideBar"
			)
			_W.lbl(brow, _t("ui.map.foreseen_formation_override"), 12, null, false, &"RowLabel")
			var lay_chk := CheckButton.new()
			lay_chk.name = "EventLayOverrideToggle"
			lay_chk.text = _t("ui.map.lay_diagram_100")
			lay_chk.button_pressed = bool(_event_preview_override.get("lay", true))
			TooltipLayer.set_tip(
				lay_chk,
				{
					"title": _t("ui.map.foreseen_lay_override"),
					"summary": _t("ui.map.recalculates_foreseen_trial_fight_odds_off_t")
				}
			)
			var cidx: int = first_foreseen_idx
			lay_chk.toggled.connect(func(on: bool): _request_event_preview_override(cidx, on))
			brow.add_child(lay_chk)
			_W.lbl(brow, "", 11, Color("#6E4600"), false, &"", "EventPreviewBusyLabel")
	_centre.refresh_focus_trap()
	_centre.queue_fit_height()


func _request_event_preview_override(choice_idx: int, lay_on: bool) -> void:
	if session == null or _busy() or not session.has_pending_event():
		return
	_event_preview_override = {"lay": lay_on}
	_request_event_preview_recompute(choice_idx)


func _request_event_preview_recompute(choice_idx: int) -> void:
	if session == null or _busy() or not session.has_pending_event() or choice_idx < 0:
		return
	_event_preview_choice = choice_idx
	_event_preview_token += 1
	_event_preview_active_token = _event_preview_token
	var st_lbl: Label = _centre.find_child("EventPreviewBusyLabel", true, false) as Label
	if st_lbl != null:
		st_lbl.text = _t("ui.map.updating_odds")
	if _fight != null and _fight.is_fight_prep_open():
		_fight.set_fight_prep_odds({}, true)
	_job_kind = "event_preview"
	_job.start(session.preview_event_choice_job(choice_idx, _event_preview_override))


func _on_event_preview_done(out: Dictionary) -> void:
	var st_lbl: Label = _centre.find_child("EventPreviewBusyLabel", true, false) as Label
	if st_lbl != null:
		st_lbl.text = ""
	if _event_preview_active_token == _event_preview_token:
		if _event_preview_choice >= 0 and _event_preview_choice < _current_event_odds.size():
			_current_event_odds[_event_preview_choice] = out.duplicate(true)
			_apply_guidance_event_card(_current_event_view, _current_event_odds)
		if _fight != null and _fight.is_fight_prep_open():
			_fight.set_fight_prep_odds(Dictionary(out.get("fight_odds", out)), false)
	if not _pending_fight_prep_cancel.is_empty():
		_prep_toggle_queue.clear()
		_fight_prep_edits_in_flight = false
		_sync_fight_prep_pending_edits()
		return
	if not _prep_toggle_queue.is_empty():
		var next_t: Dictionary = _prep_toggle_queue.pop_front()
		_on_fight_prep_changed(str(next_t.get("action", "")), next_t.get("params", null))
		return
	_sync_fight_prep_pending_edits()
	if _pending_confirmed_prep_choice >= 0:
		var q_idx: int = _pending_confirmed_prep_choice
		_pending_confirmed_prep_choice = -1
		if session != null and session.has_pending_event() and not _job.is_running():
			_dispatch_event_choice(q_idx)


func _start_multi_focus() -> void:
	if session == null or _busy() or turn == null:
		return
	var kind: String = "retreat_until_ripe" if turn.focus == TurnController.FOCUS_RETREAT_UNTIL_RIPE else "closed_door"
	var params: Dictionary = {"lifespan_warn_acknowledged": _once_per_lifespan}
	if kind == "closed_door":
		params["years"] = turn.closed_door_years
	else:
		params["recipe_id"] = turn.retreat_recipe_id
	_multi_kind = kind
	_multi_user_paused = false
	_multi_wake_detail.clear()
	_multi_digest_lines.clear()
	_tips.close_all()
	_job_kind = "multi_run"
	_job.start(session.run.bind(session.multi_begin.bind(kind, params)))


## Toggles pause/resume for active MP-03 closed-door / retreat-until-ripe auto-stepping (Space hotkey, W2-17).
func _toggle_multi_stepper_pause() -> bool:
	if not _multi_active:
		return false
	if _multi_user_paused or _multi_paused:
		_multi_user_paused = false
		_multi_stop_latched = false
		_refresh_multi_strip()
		if not _busy() and session != null and str(session.pending_blocker().get("kind", "none")) == "none":
			_step_or_continue_multi()
		else:
			_multi_auto_countdown = _multi_auto_delay()
	else:
		_multi_user_paused = true
		_multi_auto_countdown = -1.0
		_refresh_multi_strip()
	return true


## Formats a structured localized seclusion wake/pause intervention payload from [param stop_reason] and
## [param wake_detail] (`Codex P2-05/P2-06`), returning `{title, body, view_kind, view_subject}`.
func format_seclusion_wake_detail(stop_reason: String, wake_detail: Dictionary) -> Dictionary:
	var reason: String = stop_reason.strip_edges().to_lower()
	match reason:
		"quest_deadline":
			var qid: String = str(wake_detail.get("quest_id", wake_detail.get("id", "")))
			var qname: String = str(wake_detail.get("quest_name", wake_detail.get("name", "")))
			if qname == "" and qid != "" and session != null:
				var qj: Dictionary = GameQuery.quests_journal(session)
				for raw_aq in Array(qj.get("active", [])):
					if raw_aq is Dictionary and str((raw_aq as Dictionary).get("id", "")) == qid:
						qname = str((raw_aq as Dictionary).get("title", (raw_aq as Dictionary).get("name", "")))
						break
			if qname == "":
				qname = qid
			var sleft: int = int(wake_detail.get("seasons_left", wake_detail.get("seasons_until_deadline", 0)))
			return {
				"title": _tf("ui.seclusion.wake.quest_deadline.title", "Quest Deadline Approaching"),
				"body": _tf(
					"ui.seclusion.wake.quest_deadline.body",
					"{name} has {seasons} season(s) remaining.",
					{"name": qname if qname != "" else _tf("ui.seclusion.wake.quest_generic", "Active Quest"), "seasons": sleft}
				),
				"view_kind": "quests",
				"view_subject": qid,
			}
		"watched_auction":
			var apid: String = str(wake_detail.get("place_id", ""))
			var venue: String = str(wake_detail.get("venue", wake_detail.get("place_name", "")))
			if venue == "" and apid != "" and session != null:
				var pv: Dictionary = GameQuery.place(session, apid)
				venue = str(pv.get("name", ""))
			var until_s: int = int(wake_detail.get("seasons_until_open", 0))
			return {
				"title": _tf("ui.seclusion.wake.watched_auction.title", "Watched Auction Alert"),
				"body": _tf(
					"ui.seclusion.wake.watched_auction.body",
					"Auction at {venue} opens in {seasons} season(s).",
					{"venue": venue if venue != "" else _tf("ui.seclusion.wake.market_generic", "Grand Venue"), "seasons": until_s}
				),
				"view_kind": "market" if apid != "" else "economy",
				"view_subject": apid,
			}
		"upkeep_shortfall":
			var upk: int = int(
				wake_detail.get(
					"projected_lt",
					wake_detail.get("due_lt", wake_detail.get("upkeep_lt", wake_detail.get("cost_lt", 0)))
				)
			)
			var sf: int = (
				int(wake_detail.get("shortfall_lt", 0))
				if wake_detail.has("shortfall_lt")
				else (maxi(0, upk - int(wake_detail.get("have_lt", 0))) if wake_detail.has("have_lt") else 0)
			)
			return {
				"title": _tf("ui.seclusion.wake.upkeep_shortfall.title", "Upkeep Shortfall"),
				"body": _tf(
					"ui.seclusion.wake.upkeep_shortfall.body",
					"Upcoming upkeep ({upkeep}) exceeds your Spirit Stones by {shortfall}.",
					{
						"upkeep": HudReadouts.stones_text(float(upk), _loc()),
						"shortfall": HudReadouts.stones_text(float(sf), _loc()),
					}
				),
				"view_kind": "abode",
				"view_subject": "",
			}
		"ripe_herb":
			var hname: String = str(wake_detail.get("herb_name", wake_detail.get("template", wake_detail.get("item_id", ""))))
			var hage: int = roundi(float(wake_detail.get("age", 0.0)))
			return {
				"title": _tf("ui.seclusion.wake.ripe_herb.title", "Spirit Herb Ripe"),
				"body": _tf(
					"ui.seclusion.wake.ripe_herb.body",
					"{herb} ({age}y) is ready for harvest in your Spirit Field.",
					{"herb": hname if hname != "" else _tf("ui.seclusion.wake.herb_generic", "Spirit Herb"), "age": hage}
				),
				"view_kind": "abode",
				"view_subject": "",
			}
		"open_secret_realm":
			var sr_name: String = str(wake_detail.get("place_name", wake_detail.get("place_id", "")))
			var sr_pid: String = str(wake_detail.get("place_id", ""))
			return {
				"title": _tf("ui.seclusion.wake.secret_realm.title", "Secret Realm Opened"),
				"body": _tf(
					"ui.seclusion.wake.secret_realm.body",
					"{place} has opened across the continent.",
					{"place": sr_name if sr_name != "" else _tf("ui.seclusion.wake.secret_realm_generic", "A Secret Realm")}
				),
				"view_kind": "place" if sr_pid != "" else "places",
				"view_subject": sr_pid,
			}
		"heart_demon":
			var hd_desc: String = str(wake_detail.get("desc", wake_detail.get("reason", "")))
			return {
				"title": _tf("ui.seclusion.wake.heart_demon.title", "Heart Demon Stirred"),
				"body": hd_desc if hd_desc != "" else _tf(
					"ui.seclusion.wake.heart_demon.body",
					"Inner turmoil interrupted your closed-door meditation. Tend your Dao Heart before continuing."
				),
				"view_kind": "character",
				"view_subject": "",
			}
		"bottleneck", "breakthrough":
			return {
				"title": _tf("ui.seclusion.wake.bottleneck.title", "Bottleneck Reached"),
				"body": _tf(
					"ui.seclusion.wake.bottleneck.body",
					"Your Tu Vi is full. Open Character to prepare your Realm Breakthrough."
				),
				"view_kind": "character",
				"view_subject": "",
			}
		"lifespan_warning":
			return {
				"title": _tf("ui.seclusion.wake.lifespan.title", "Lifespan Warning"),
				"body": _tf(
					"ui.seclusion.wake.lifespan.body",
					"Your remaining lifespan is running low."
				),
				"view_kind": "character",
				"view_subject": "",
			}
		"health_below_half":
			return {
				"title": _tf("ui.seclusion.wake.health.title", "Injury / Health Warning"),
				"body": _tf(
					"ui.seclusion.wake.health.body",
					"Your vitality dropped below half during seclusion."
				),
				"view_kind": "character",
				"view_subject": "",
			}
		"companion_alert":
			return {
				"title": _tf("ui.seclusion.wake.companion.title", "Companion Alert"),
				"body": _tf(
					"ui.seclusion.wake.companion.body",
					"A spirit beast or insect colony requires your attention."
				),
				"view_kind": "beasts",
				"view_subject": "",
			}
		_:
			return {
				"title": _tf("ui.seclusion.wake.paused_player.title", "Seclusion Paused"),
				"body": _tf(
					"ui.seclusion.wake.paused_player.body",
					"Press Continue Anyway or Space to resume seclusion."
				),
				"view_kind": "",
				"view_subject": "",
			}


func _on_multi_intervention_view_pressed() -> void:
	if _multi_intervention_view_kind == "":
		return
	match _multi_intervention_view_kind:
		"place":
			if _multi_intervention_view_subject != "" and _map != null:
				_map.jump_to_place(_multi_intervention_view_subject)
				_open_place_details(_multi_intervention_view_subject)
		"places":
			_toggle_places(_places_button)
		"market":
			_open_market(_multi_intervention_view_subject if _multi_intervention_view_subject != "" else _here_id())
		"abode":
			_open_full("abode", "")
		_:
			_open_window(_multi_intervention_view_kind, _multi_intervention_view_subject, "", _end_turn)


func _on_multi_intervention_meditate_pressed() -> void:
	if session == null or _busy():
		return
	_on_window_action("seclusion", "meditate_heart_demon", [])


func _refresh_multi_strip() -> void:
	if not _multi_active or _sealing_strip.visible:
		_multi_strip.visible = false
		if _multi_intervention_card != null:
			_multi_intervention_card.visible = false
		return
	_multi_strip.visible = true
	var title_k: String = _t(
		"ui.map.retreat_until_ripe" if _multi_kind == "retreat_until_ripe" else "ui.map.closed_door_retreat"
	)
	var is_paused_now: bool = _multi_paused or _multi_user_paused
	var wake_info: Dictionary = format_seclusion_wake_detail(
		_multi_stop_reason if _multi_paused else "player_stop",
		_multi_wake_detail if _multi_paused else {}
	)
	var status_s: String = (" · " + str(wake_info.get("title", ""))) if is_paused_now else ""
	_multi_label.text = (
		"%s: %d / %d %s%s" % [title_k, _multi_elapsed, maxi(1, _multi_planned), _t("ui.map.seasons"), status_s]
	)
	_multi_bar.min_value = 0.0
	_multi_bar.max_value = float(maxi(1, _multi_planned))
	_multi_bar.value = float(_multi_elapsed)
	if _multi_intervention_card != null:
		_multi_intervention_card.visible = _multi_paused
		if _multi_paused:
			if _multi_intervention_title != null:
				_multi_intervention_title.text = str(wake_info.get("title", ""))
			if _multi_intervention_body != null:
				_multi_intervention_body.text = str(wake_info.get("body", ""))
			_multi_intervention_view_kind = str(wake_info.get("view_kind", ""))
			_multi_intervention_view_subject = str(wake_info.get("view_subject", ""))
			if _multi_intervention_view_btn != null:
				_multi_intervention_view_btn.visible = _multi_intervention_view_kind != ""
			if _multi_intervention_meditate_btn != null:
				_multi_intervention_meditate_btn.visible = (
					_multi_stop_reason.strip_edges().to_lower() == "heart_demon"
				)
				_multi_intervention_meditate_btn.disabled = _busy()
	_multi_stop_btn.text = _t("ui.map.stop_latched" if _multi_stop_latched else "ui.map.stop_esc")
	_multi_stop_btn.disabled = _multi_stop_latched or _multi_paused
	_multi_step_btn.text = _t("ui.map.continue" if is_paused_now else "ui.map.advance_season")
	_multi_step_btn.disabled = _busy()


func _multi_auto_delay() -> float:
	var reduced: bool = (_settings != null and bool(_settings.value("reduced_motion"))) or InputGuards.should_reduce_animation()
	if reduced:
		return 0.02
	# FP-29: adaptive faster cadence for long retreats while still pausing cleanly on every stop/event/bottleneck.
	if _multi_planned >= 40:
		return 0.05
	if _multi_planned >= 16:
		return 0.07
	return 0.10


func _tick_multi_auto_stepper(delta: float) -> void:
	if session == null or _busy() or _needs_succession():
		return
	if str(session.pending_blocker().get("kind", "none")) != "none":
		return
	if (
		_menu.visible
		or _centre.visible
		or _fight.visible
		or _full.visible
		or _comparison.visible
		or _win.visible
		or (_perk_picker != null and _perk_picker.visible)
		or (_way_glimpse_modal != null and _way_glimpse_modal.visible)
		or (_mat_picker != null and _mat_picker.visible)
		or (_z7_modal_holder != null and (_z7_modal_holder.visible or _z7_modal_holder.get_child_count() > 0))
	):
		return
	if _multi_auto_countdown >= 0.0:
		if not _multi_active or _multi_paused or _multi_user_paused or _multi_stop_latched:
			_multi_auto_countdown = -1.0
			return
		_multi_auto_countdown -= delta
		if _multi_auto_countdown <= 0.0:
			_multi_auto_countdown = -1.0
			_step_or_continue_multi()
	elif _sealing_auto_countdown >= 0.0:
		var sj_now: Variant = GameQuery.sealing_job(session)
		if not (sj_now is Dictionary) or bool((sj_now as Dictionary).get("paused", false)) or _multi_stop_latched:
			_sealing_auto_countdown = -1.0
			return
		_sealing_auto_countdown -= delta
		if _sealing_auto_countdown <= 0.0:
			_sealing_auto_countdown = -1.0
			_on_window_action("talismans", "multi_step", [])


## Realm-scaled Closed-Door Retreat year choices (FP-29: adds 25y for Kết Đan+ and 50y for Nguyên Anh+).
static func closed_door_year_choices_for_realm(realm_index: int) -> Array[int]:
	var out: Array[int] = [1, 3, 5, 10]
	if realm_index >= 2:
		out.append(25)
	if realm_index >= 3:
		out.append(50)
	return out


func _estimate_years_to_bottleneck(fp_cd_1y: Dictionary) -> int:
	if session == null or gd == null:
		return 0
	var cv: Dictionary = GameQuery.character(session, "")
	var cult: Dictionary = Dictionary(cv.get("cultivation", {}))
	if bool(cult.get("held", false)) or bool(cult.get("top", false)):
		return 0
	var snap: Dictionary = StateSnapshot.take(session)
	var realm_idx: int = int(snap.get("realm_index", 0))
	var cur_lv: int = int(cv.get("level", 1))
	var cur_tv: float = float(cult.get("tu_vi", 0.0))
	var band: Array = Ladder.band(gd, realm_idx)
	if band.size() < 2:
		return 0
	var hi_lv: int = int(band[1])
	var rem_tv: float = 0.0
	if cur_lv < hi_lv:
		rem_tv += maxf(0.0, Ladder.level_cost(gd, cur_lv) - cur_tv)
		for lv in range(cur_lv + 1, hi_lv):
			rem_tv += Ladder.level_cost(gd, lv)
		if realm_idx < gd.realms().size() - 1:
			rem_tv += Ladder.bar_cost(gd, realm_idx)
	elif realm_idx < gd.realms().size() - 1:
		rem_tv += maxf(0.0, Ladder.bar_cost(gd, realm_idx) - cur_tv)
	if rem_tv <= 0.0:
		return 0
	var gain_1y: float = float(Dictionary(fp_cd_1y.get("expected_gain", {})).get("min", 0.0))
	if gain_1y <= 1e-6:
		return 0
	var max_y: int = maxi(10, int(gd.session().closed_door.max_years))
	return clampi(ceili(rem_tv / gain_1y), 1, max_y)


func _build_closed_door_option(
	fp_cd: Dictionary, years: int, tax_note: String, until_bn: bool = false
) -> Dictionary:
	var cd_can: Dictionary = Dictionary(fp_cd.get("can_do", {}))
	var enabled: bool = bool(cd_can.get("ok", true))
	var seasons_n: int = maxi(4, int(fp_cd.get("seasons", years * 4)))
	var life_y: float = float(fp_cd.get("lifespan_years", float(years)))
	var exp_g: Dictionary = Dictionary(fp_cd.get("expected_gain", {})).duplicate(true)
	var cost_d: Dictionary = Dictionary(fp_cd.get("cost", {})).duplicate(true)
	var upkeep_bd: Dictionary = Dictionary(cost_d.get("upkeep_breakdown", {})).duplicate(true)
	var retained_v: float = float(exp_g.get("retained_tu_vi", exp_g.get("min", 0.0)))
	var gross_v: float = float(exp_g.get("gross_tu_vi", retained_v))
	var stops_bn: bool = bool(exp_g.get("stops_at_bottleneck", false))
	var stop_seasons: int = int(exp_g.get("expected_stop_seasons", seasons_n))
	var lt_upkeep: int = int(upkeep_bd.get("total", cost_d.get("linh_thach", 0)))
	var shortfall_lt: int = int(exp_g.get("upkeep_shortfall", 0))
	var threatened_q: Array = Array(exp_g.get("threatened_quests", [])).duplicate(true)
	var rb_key: String = str(fp_cd.get("risk_band", ""))
	var deltas: Array = []
	if retained_v > 0.0 or gross_v > 0.0:
		var ret_str: String = (
			HudReadouts.stones_text(retained_v, _loc()) if retained_v >= 100.0 else ("%.1f" % retained_v)
		)
		var gross_str: String = (
			HudReadouts.stones_text(gross_v, _loc()) if gross_v >= 100.0 else ("%.1f" % gross_v)
		)
		var gain_txt: String = (
			_tf(
				"ui.focus.tu_vi_retained_vs_gross",
				"Retained +{retained} / Gross +{gross} Tu Vi",
				{"retained": ret_str, "gross": gross_str}
			)
			if (stops_bn and gross_v > retained_v + 0.05)
			else _t("ui.focus.closed_door_tu_vi_gain", {"p0": ret_str})
		)
		deltas.append({"text": gain_txt, "tone": "jade", "icon": "tu_vi"})
	if stops_bn and stop_seasons > 0 and stop_seasons < seasons_n:
		deltas.append(
			{
				"text": _tf(
					"ui.focus.stops_bottleneck_seasons",
					"Stops ~{n}s (bottleneck)",
					{"n": stop_seasons}
				),
				"tone": "gilt",
				"icon": "sym_time",
			}
		)
	deltas.append(
		{
			"text": "%s (%s)" % [_t("ui.focus.years_short", {"p0": years}), format_season_cost_text(seasons_n)],
			"tone": "gilt",
			"icon": "sym_time",
		}
	)
	deltas.append({"text": "-%dy" % roundi(life_y), "tone": "gilt", "icon": "lifespan"})
	if lt_upkeep > 0:
		deltas.append(
			{
				"text": _tf(
					"ui.focus.projected_upkeep_lt",
					"Projected upkeep: {lt} LT",
					{"lt": HudReadouts.stones_text(float(lt_upkeep), _loc())}
				),
				"tone": "cinnabar" if shortfall_lt > 0 else "gilt",
				"icon": "linh_thach",
			}
		)
	if not threatened_q.is_empty():
		deltas.append(
			{
				"text": _tf(
					"ui.focus.threatened_quests_chip",
					"{n} threatened quest(s)",
					{"n": threatened_q.size()}
				),
				"tone": "cinnabar",
				"icon": "status_warn",
			}
		)
	if rb_key != "":
		var rb: Dictionary = HudReadouts.format_risk_band(rb_key, _loc())
		var rb_ic: String = "status_shield" if rb_key.to_lower() in ["none", "low"] else "status_warn"
		deltas.append({"text": str(rb.get("label", rb_key)), "tone": str(rb.get("tone", "ink")), "icon": rb_ic})
	var lbl: String = (
		_t("ui.focus.closed_door_until_bottleneck_title", {"p0": years})
		if until_bn
		else _t("ui.map.closed_door_retreat_yr", {"p0": years})
	)
	return {
		"id": TurnController.FOCUS_CLOSED_DOOR,
		"label": lbl,
		"note": _t("ui.map.multi_season_seclusion_pauses_on_stops_or_es") + tax_note,
		"enabled": enabled,
		"reason": str(cd_can.get("reason", _t("ui.map.must_be_at_home_or_your_sect_with_enough_lif"))),
		"risk_band": rb_key,
		"years": years,
		"seasons": seasons_n,
		"expected_gain": exp_g,
		"cost": cost_d,
		"projected_upkeep": upkeep_bd,
		"threatened_quests": threatened_q,
		"retreat_wake_prefs": GameQuery.retreat_wake_prefs(session) if session != null else {},
		"deltas": deltas,
	}


func _attach_closed_door_duration_picker(bn_years_override: int = -1) -> void:
	if _comparison == null or turn == null or session == null:
		return
	var card: Node = _comparison.find_child("OptionCard_closed_door", true, false)
	if card == null:
		return
	var content: Node = card.get_node_or_null("CardContent")
	if content == null:
		return
	var old_row: Node = content.get_node_or_null("ClosedDoorDurationRow")
	if old_row != null:
		content.remove_child(old_row)
		old_row.queue_free()
	var realm_idx: int = int(StateSnapshot.take(session).get("realm_index", 0))
	var choices: Array[int] = closed_door_year_choices_for_realm(realm_idx)
	var bn_years: int = bn_years_override
	if bn_years < 0:
		var fp_1y: Dictionary = Dictionary(
			Dictionary(GameQuery.focus_previews(session, {"travel_dest_id": turn.destination_id, "closed_door_years": 1}).get("focuses", {})).get(
				"ClosedDoor", {}
			)
		)
		bn_years = _estimate_years_to_bottleneck(fp_1y)
	var fy: Dictionary = GameQuery.season_focus_yield(session)
	var tax_note: String = (
		_t("ui.map.yield_season_spent", {"p0": int(fy.get("pct", 100)), "p1": "%.2f" % float(fy.get("used", 0.0))})
		if float(fy.get("used", 0.0)) > 0.0
		else ""
	)
	var dur_row := _W.hflow(content, 5, 4, "ClosedDoorDurationRow")
	dur_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dur_lbl := _W.lbl(dur_row, _t("ui.focus.duration"), 12, Illustrated.GILT, false, &"RowLabel")
	dur_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var entries: Array[Dictionary] = []
	for yr in choices:
		var y_val: int = int(yr)
		var is_active: bool = (not _draft_until_bottleneck) and _draft_closed_door_years == y_val
		var b := _W.btn(
			dur_row,
			_t("ui.focus.years_short", {"p0": y_val}),
			Callable(),
			"ClosedDoorYears_%d" % y_val,
			&"CommitButton" if is_active else &"",
			Vector2(42, 26),
			{
				"title": _t("ui.map.closed_door_retreat_yr", {"p0": y_val}),
				"summary": _t("ui.focus.closed_door_duration_tip", {"p0": y_val, "p1": y_val * 4})
			}
		)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entries.append({"btn": b, "years": y_val, "is_bn": false})
	if bn_years > 0:
		var bn_active: bool = _draft_until_bottleneck and _draft_closed_door_years == bn_years
		var bn_btn := _W.btn(
			dur_row,
			_t("ui.focus.until_bottleneck"),
			Callable(),
			"ClosedDoorYears_bottleneck",
			&"CommitButton" if bn_active else &"",
			Vector2(96, 26),
			{
				"title": _t("ui.focus.until_bottleneck"),
				"summary": _t("ui.focus.until_bottleneck_tip", {"p0": bn_years, "p1": bn_years * 4})
			}
		)
		bn_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entries.append({"btn": bn_btn, "years": bn_years, "is_bn": true})
	for i in entries.size():
		var ent: Dictionary = entries[i]
		var y_pick: int = int(ent.years)
		var is_bn_pick: bool = bool(ent.is_bn)
		(ent.btn as Button).pressed.connect(
			func():
				_draft_closed_door_years = y_pick
				_draft_until_bottleneck = is_bn_pick
				for j in entries.size():
					var ej: Dictionary = entries[j]
					var active_j: bool = (bool(ej.is_bn) == is_bn_pick) and (int(ej.years) == y_pick)
					(ej.btn as Button).theme_type_variation = &"CommitButton" if active_j else &""
				# FP-29: immediately re-query focus_previews and rebuild gain/upkeep/risk delta chips live!
				var fresh_fp: Dictionary = Dictionary(
					Dictionary(
						GameQuery.focus_previews(
							session,
							{
								"travel_dest_id": turn.destination_id,
								"closed_door_years": y_pick,
								"retreat_recipe_id": turn.retreat_recipe_id,
							}
						).get("focuses", {})
					).get("ClosedDoor", {})
				)
				var fresh_opt: Dictionary = _build_closed_door_option(fresh_fp, y_pick, tax_note, is_bn_pick)
				_comparison.update_option_preview(TurnController.FOCUS_CLOSED_DOOR, fresh_opt)
				var sel_btn: Button = card.find_child("OptionSelect_closed_door", true, false) as Button
				if sel_btn != null and not sel_btn.disabled and not sel_btn.button_pressed:
					sel_btn.button_pressed = true
		)
	_comparison.fit_height()


func _latch_multi_stop() -> void:
	if session == null:
		return
	_multi_auto_countdown = -1.0
	_sealing_auto_countdown = -1.0
	_pending_prep_choice_index = -1
	_pending_confirmed_prep_choice = -1
	_pending_prep_action.clear()
	_pending_confirmed_prep_action.clear()
	_pending_post_fight_choice.clear()
	_pending_post_fight_quest.clear()
	_pending_post_fight_interact.clear()
	session.multi_latch_stop()
	_multi_stop_latched = true
	_refresh_turn_button()


func _step_or_continue_multi() -> void:
	if session == null or _busy() or not _multi_active:
		return
	_multi_user_paused = false
	_multi_auto_countdown = -1.0
	_tips.close_all()
	_job_kind = "multi_run"
	_job.start(
		session.run.bind(
			(
				session.multi_continue
				if _multi_paused
				else session.multi_step.bind({"lifespan_warn_acknowledged": _once_per_lifespan})
			)
		)
	)


func _end_multi_early() -> void:
	if session == null or _busy() or not _multi_active:
		return
	_multi_auto_countdown = -1.0
	_tips.close_all()
	_job_kind = "multi_run"
	_job.start(session.run.bind(session.multi_end.bind({"replan_ratings": true})))


## Appends multi-season seclusion/retreat lines into [member _multi_digest_lines] without duplicating
## earlier lines across pause/resume cycles (`Codex P2-06`).
static func merge_multi_digest_lines(existing: Array, incoming: Array) -> Array:
	var out: Array = existing.duplicate()
	var seen: Dictionary = {}
	for raw_e in out:
		var se: String = str(raw_e).strip_edges()
		if se != "":
			seen[se] = true
	for raw_in in incoming:
		var s: String = str(raw_in)
		var st: String = s.strip_edges()
		if st == "":
			if not out.is_empty() and str(out[out.size() - 1]).strip_edges() != "":
				out.append("")
			continue
		if seen.has(st):
			continue
		seen[st] = true
		out.append(s)
	return out


func _on_multi_run_done(out: Dictionary) -> void:
	_multi_auto_countdown = -1.0
	if bool(out.get("lifespan_warn_triggered", false)):
		_once_per_lifespan = true
	if bool(out.get("lifespan_warn_reset", false)):
		_once_per_lifespan = false
	var lines: Array = Array(out.get("lines", []))
	_multi_digest_lines = merge_multi_digest_lines(_multi_digest_lines, lines)
	if not bool(out.get("ok", false)):
		_multi_active = false
		_multi_paused = false
		_multi_user_paused = false
		_multi_stop_latched = false
		_multi_wake_detail.clear()
		_refresh()
		_toast_or_note(str(lines[0]) if not lines.is_empty() else _t("ui.map.seclusion_could_not_continue"))
		return
	_multi_elapsed = int(out.get("elapsed_seasons", _multi_elapsed))
	_multi_planned = maxi(1, int(out.get("planned_seasons", _multi_planned)))
	var done: bool = bool(out.get("done", false))
	_multi_paused = bool(out.get("paused", false))
	_multi_stop_reason = str(out.get("stop_reason", ""))
	_multi_wake_detail = (
		Dictionary(out.get("wake_detail", {})).duplicate(true)
		if (_multi_paused and out.get("wake_detail") is Dictionary)
		else {}
	)
	_multi_stop_latched = bool(out.get("stop_latched", false))
	_multi_active = not done
	_advance_guidance_season_counters()
	_rebuild_places()
	_refresh()
	_maybe_trigger_milestone_payoffs("multi_run", out)
	consume_newly_earned_achievements(out)
	if _needs_succession():
		_multi_active = false
		_multi_wake_detail.clear()
		_open_full("succession")
		return
	if session.has_pending_event() or session.has_pending_mercy():
		_show_event()
		return
	if done:
		_multi_user_paused = false
		_multi_wake_detail.clear()
		if _audio != null and _audio.cues != null:
			_audio.cues.play_seclusion_complete()
		var d_lines: Array = _append_season_achievement_echo(_multi_digest_lines.duplicate())
		_multi_digest_lines.clear()
		_centre_summary(
			_t("ui.map.retreat_digest" if _multi_kind == "retreat_until_ripe" else "ui.map.seclusion_digest"), d_lines
		)
	elif _multi_paused:
		if _audio != null and _audio.cues != null:
			_audio.cues.play_seclusion_pause()
	elif (
		not _multi_paused
		and not _multi_user_paused
		and not _multi_stop_latched
		and str(session.pending_blocker().get("kind", "none")) == "none"
	):
		_multi_auto_countdown = _multi_auto_delay()


## Display-only Side-Trees fixture for `--dao-do-side-trees` and `--dao-do-polish` visual evidence captures (m2-gd-007).
## Reads templates strictly through `DataRegistry`/`GameData` (never mutates session or WorldDB).
func _dao_do_side_trees_fixture() -> Dictionary:
	var l: Loc = _loc()
	var fmt: LocaleFormat = l.fmt if (l != null and l.fmt != null) else LocaleFormat.new(gd.file("l10n_config"), l, gd)
	var make_tree := func(
		tid: String, kind: String, src_id: String, dname: String, badge: String, tmpl_id: String, ranks: Dictionary
	) -> Dictionary:
		var tmpl: Dictionary = SideTree.template(gd, tmpl_id)
		var nodes_out: Array = []
		var max_p: int = 0
		var spent: int = 0
		for raw_n in Array(tmpl.get("nodes", [])):
			var nd: Dictionary = (raw_n as Dictionary).duplicate(true)
			var mr: int = maxi(1, int(nd.get("max_rank", 1)))
			var rk: int = mini(mr, int(ranks.get(str(nd.get("id", "")), 0)))
			nd["max_rank"] = mr
			nd["rank"] = rk
			var per: Array = []
			var act: Array = []
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var sc: Array = Array(m.get("scope", []))
				var suf: String = (" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else ""
				per.append(fmt.format_mod(str(m.get("stat", "")), float(m.get("value", 0.0))) + suf)
				if rk > 0:
					act.append(fmt.format_mod(str(m.get("stat", "")), float(m.get("value", 0.0)) * float(rk)) + suf)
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
			"nodes": nodes_out
		}
	return {
		"points": 8,
		"open_dao_marks": 5,
		"side_tree_points_spent": 4,
		"way_points_spent": 0,
		"points_total": 17,
		"next_points": "Next: level 4 +1, Luyện Khí trung kỳ +13, Trúc Cơ breakthrough +31",
		"event_waiting": false,
		"trees":
		[
			make_tree.call(
				"tech:dia_kim",
				SideTree.KIND_TECHNIQUE,
				"dia_kim",
				"Canh Kim Địa Quyết",
				"Main Technique",
				"tech_kim",
				{"root": 1, "edge_1": 1, "focus_1": 1}
			),
			make_tree.call(
				"tech:dia_hoa", SideTree.KIND_TECHNIQUE, "dia_hoa", "Xích Diễm Địa Quyết", "Auxiliary", "tech_hoa", {}
			),
			make_tree.call(
				"item:fix_sword_1",
				SideTree.KIND_ITEM,
				"fix_sword_1",
				"Rain-Calling Flying Sword (Hoán Vũ Phi Kiếm)",
				"Equipped Treasure",
				"item_blade",
				{"root": 1}
			),
		]
	}


## Display-only The Way (`Đạo`) fixture for `the_way_tab` visual evidence captures (`m3-way-004`, `AC-DAO-15`).
## Reads Way graphs strictly from frozen `gd` (`DaoWay`); never mutates session or WorldDB.
func _the_way_tab_fixture() -> Dictionary:
	var l: Loc = _loc()
	var fmt: LocaleFormat = l.fmt if (l != null and l.fmt != null) else LocaleFormat.new(gd.file("l10n_config"), l, gd)
	var cost_per: int = DaoWay.node_cost(gd)
	var unspent_pts: int = 5
	var kiem_open: Array = []
	for nid in DaoWay.shortest_path(gd, "kiem", 0, 155):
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
			var is_rival_locked: bool = wid == "kiem" and nid == 156 and open_set.has(155)
			var mod_lines: Array = []
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var sc: Array = Array(m.get("scope", []))
				mod_lines.append(
					(
						fmt.format_mod(str(m.get("stat", "")), float(m.get("value", 0.0)))
						+ ((" [%s]" % ",".join(PackedStringArray(sc))) if not sc.is_empty() else "")
					)
				)
			nd.merge(
				{
					"open": is_open,
					"cost": 0 if (is_open or nid == start_id) else cost_per,
					"adjacent": is_adj,
					"buyable": (not is_open) and is_adj and (not is_rival_locked) and (unspent_pts >= cost_per),
					"affordable": unspent_pts >= cost_per,
					"shortfall": 0 if is_open else maxi(0, cost_per - unspent_pts),
					"rival_locked": is_rival_locked,
					"lock_reason_code": "rival_locked" if is_rival_locked else ("already_open" if is_open else ""),
					"lock_reason": "Rival to Nhất Kiếm (One Sword) (Kiếm Đạo)." if is_rival_locked else "",
					"shared_minor_duplicate": false,
					"shared_minor_source_way": "",
					"dead_end": false,
					"mod_lines": mod_lines,
					"marginal_gains": [],
					"cap_warning": false,
					"advisor_warning_id": "",
					"advisor_text": ""
				},
				true
			)
			nodes_out.append(nd)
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
			"points_spent": maxi(0, open_set.size() - 1) * cost_per,
			"open_nodes": open_set.keys(),
			"facets": Array(w.get("facets", [])).duplicate(true),
			"theme_stats": Array(w.get("theme_stats", [])).duplicate(true),
			"nodes": nodes_out,
			"edges": DaoWay.way_edges(gd, wid).duplicate(true)
		}
	var w_kiem: Dictionary = build_way.call("kiem", kiem_open, "keystoned")
	var w_hoa: Dictionary = build_way.call("hoa", [0], "glimpsed")
	var thoi_all: Array = DaoWay.way_nodes(gd, "thoi").map(func(nv): return int((nv as Dictionary).get("id", 0)))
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
		"ways": [w_kiem, w_hoa, w_thoi]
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
	var sb := _W.sb(Color("#24150E", 0.96), Color("#C9A25A", 0.98), 2, 4, 10.0, 6.0, 6, Color(0.03, 0.02, 0.01, 0.58))
	sb.content_margin_right = 8.0
	_gp_banner.add_theme_stylebox_override(&"panel", sb)
	_gp_banner.mouse_entered.connect(func(): _gp_banner_hovered = true)
	_gp_banner.mouse_exited.connect(func(): _gp_banner_hovered = false)
	var row := _W.hbox(_gp_banner, 8, "GpBannerRow")
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_gp_banner_glyph.name = "GpBannerGlyph"
	_gp_banner_glyph.text = "碑"
	_W.ctl(
		_gp_banner_glyph,
		{"fs": 16, "fc": Color("#F6DC8A"), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	row.add_child(_gp_banner_glyph)
	_gp_banner_label.name = "GpBannerText"
	_gp_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gp_banner_label.max_lines_visible = 2
	_gp_banner_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	_W.ctl(
		_gp_banner_label,
		{
			"min": Vector2(220.0, 0.0),
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"fs": 13,
			"fc": Color("#F4EAD0"),
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	row.add_child(_gp_banner_label)
	_gp_banner_jump.name = "GpBannerJumpButton"
	_gp_banner_jump.text = _t("ui.hud.gp.jump_works")
	_W.ctl(_gp_banner_jump, {"fm": Control.FOCUS_ALL, "sfv": Control.SIZE_SHRINK_CENTER, "min": Vector2(32, 32)})
	_gp_banner_jump.pressed.connect(
		func():
			var target: Dictionary = _gp_banner_active.duplicate(true)
			_dismiss_gp_banner()
			if not target.is_empty():
				jump_to_great_project(target)
	)
	row.add_child(_gp_banner_jump)
	_gp_banner_close.name = "GpBannerCloseButton"
	_gp_banner_close.text = "×"
	_W.ctl(
		_gp_banner_close,
		{
			"fm": Control.FOCUS_ALL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"min": Vector2(32, 32),
			"a11y": _t("ui.focus.close"),
			"tip": _t("ui.common.dismiss")
		}
	)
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
	if _gp_banner_elapsed >= maxf(0.1, float(_cfg.get("gp_banner_seconds", GP_BANNER_SECONDS))):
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
	var is_setback: bool = _gp_event_type(ev) in ["great_project_setback", "great_project_decayed"]
	var text: String = _loc().render_chronicle(ev)
	var jump_lbl: String = _t(
		"ui.hud.gp.jump_abode" if _gp_event_holder_kind(ev) == "player" else "ui.hud.gp.jump_works"
	)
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
		if raw is Dictionary and str((raw as Dictionary).get("place_id", "")) != "":
			_gp_prev_by_place[str((raw as Dictionary)["place_id"])] = (raw as Dictionary).duplicate(true)


func _process_season_great_project_events(result: Dictionary) -> Array[Dictionary]:
	var collected: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	var add_ev := func(ev: Dictionary) -> void:
		var ek: String = _gp_event_dedup_key(ev)
		if not seen_keys.has(ek):
			seen_keys[ek] = true
			collected.append(ev.duplicate(true))
	for raw_ev in Array(result.get("events", [])):
		if raw_ev is Dictionary and _gp_event_type(raw_ev as Dictionary) != "":
			add_ev.call(raw_ev as Dictionary)
	if session != null and not _busy():
		for raw_n in Array(GameQuery.event_news(session, 50).get("news", [])):
			if not (raw_n is Dictionary) or _gp_event_type(raw_n as Dictionary) == "":
				continue
			var eid: String = str((raw_n as Dictionary).get("id", ""))
			if eid != "":
				if _gp_seen_event_ids.has(eid):
					continue
				_gp_seen_event_ids[eid] = true
			add_ev.call(raw_n as Dictionary)
		var cur_list: Array = GameQuery.map_great_projects(session)
		for raw_cur in cur_list:
			if not (raw_cur is Dictionary):
				continue
			var pid: String = str((raw_cur as Dictionary).get("place_id", ""))
			if pid == "" or not _gp_prev_by_place.has(pid):
				continue
			var ev_s: Dictionary = _synthesize_gp_transition_event(
				_gp_prev_by_place[pid] as Dictionary, raw_cur as Dictionary
			)
			if not ev_s.is_empty():
				add_ev.call(ev_s)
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
		var kind: String = str(params.get("kind", ""))
		if (
			ev_type
			in ["great_project_completed", "great_project_stage", "great_project_refined", "great_project_repaired"]
		):
			_play_gp_sfx("sfx_gp_stage_complete")
		elif ev_type in ["great_project_setback", "great_project_decayed"]:
			_play_gp_sfx("sfx_gp_setback")
		if (
			ev_type == "great_project_completed"
			or (ev_type == "great_project_setback" and (bool(params.get("is_patron", false)) or hkind == "player"))
		):
			var is_completed: bool = ev_type == "great_project_completed"
			_upsert_gp_alert(
				{
					"id": "gp:%s:%s:%d" % [ev_type, pid, sidx],
					"group": "opportunity" if is_completed else "warning",
					"kind": "great_project",
					"severity": "goal" if is_completed else "warn",
					"icon_key": "dao" if is_completed else "health",
					"snoozable": true,
					"escalate_seasons": 0,
					"title_key": "ui.hud.gp.alert_completed" if is_completed else "ui.hud.gp.alert_setback",
					"params":
					{
						"project": _gp_kind_display(kind, str(params.get("project_name", ""))),
						"place": str(params.get("place_name", pid)),
						"kind": kind
					},
					"text": rendered,
					"summary": rendered,
					"target_window": "great_project",
					"target_subject": pid,
					"gp_event": ev.duplicate(true),
				}
			)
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
		al["params"] = {
			"project": _gp_kind_display(kind, str(params.get("project_name", ""))),
			"place": str(params.get("place_name", "")),
			"kind": kind
		}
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
	if tk.begins_with("history.") and tk.substr(8) in GP_CHRONICLE_TYPES:
		return tk.substr(8)
	return ""


static func _gp_event_holder_kind(ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(ev.get("text_params", data.get("text_params", {})))
	return str(ev.get("holder_kind", data.get("holder_kind", params.get("holder_kind", "")))).strip_edges()


static func _gp_event_dedup_key(ev: Dictionary) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(ev.get("text_params", data.get("text_params", {})))
	return (
		"%s|%s|%d|%d"
		% [
			_gp_event_type(ev),
			str(params.get("place_id", ev.get("place_id", data.get("place_id", "")))),
			int(params.get("stage", 0)),
			int(params.get("refinement", 0))
		]
	)


static func _normalize_gp_event(ev: Dictionary) -> Dictionary:
	var out: Dictionary = ev.duplicate(true)
	var ev_type: String = _gp_event_type(out)
	if ev_type == "":
		return out
	var data: Dictionary = Dictionary(out.get("data", {})) if out.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(out.get("text_params", data.get("text_params", {}))).duplicate(true)
	for pk in ["place_id", "province_id", "kind"]:
		if not params.has(pk):
			params[pk] = str(out.get(pk, data.get(pk, "")))
	if not params.has("holder_kind"):
		params["holder_kind"] = _gp_event_holder_kind(out)
	out["type"] = ev_type
	out["text_key"] = "history." + ev_type
	out["text_params"] = params
	data.merge(
		{
			"text_key": "history." + ev_type,
			"text_params": params.duplicate(true),
			"place_id": str(params.get("place_id", "")),
			"province_id": str(params.get("province_id", "")),
			"holder_kind": str(params.get("holder_kind", ""))
		},
		true
	)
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
		ev_type = (
			"great_project_completed"
			if (max_s > 0 and c_stage >= max_s and c_ss == "intact")
			else "great_project_stage"
		)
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
		"is_patron": bool(cur.get("is_patron", false))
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
	var hkind: String = (
		str(payload.get("holder_kind", params.get("holder_kind", data.get("holder_kind", "")))).strip_edges()
	)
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
			prov_num = _map.province_at(_map.tile_to_local(Vector2i(int(p_info.tile[0]), int(p_info.tile[1]))))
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
	if raw is int or raw is float:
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
		var ev_copy: Dictionary = (events[i] as Dictionary).duplicate(true)
		var jump_txt: String = _t(
			"ui.hud.gp.jump_abode" if _gp_event_holder_kind(ev_copy) == "player" else "ui.hud.gp.jump_works"
		)
		var row := _W.hbox(eff_box, 8, "GpSummaryLinkRow_%d" % i)
		var lb := _W.link(
			row,
			"%s — %s" % [jump_txt, _loc().render_chronicle(ev_copy)],
			func(): jump_to_great_project(ev_copy),
			"GpSummaryJump_%d" % i,
			{"id": "summary_gp:%d" % i, "title": jump_txt, "summary": _loc().render_chronicle(ev_copy)}
		)
		lb.focus_mode = Control.FOCUS_ALL
		added += 1
	if added > 0:
		eff_box.visible = true


static func _find_news_card_body_col(card: Control) -> VBoxContainer:
	if card == null:
		return null
	var named: VBoxContainer = card.find_child("CardBodyCol", true, false) as VBoxContainer
	if named != null:
		return named
	if card.get_child_count() > 0:
		var c0: Node = card.get_child(0)
		if c0 is VBoxContainer:
			return c0 as VBoxContainer
		if c0 is HBoxContainer and c0.get_child_count() > 1 and c0.get_child(1) is VBoxContainer:
			return c0.get_child(1) as VBoxContainer
	return null


func _attach_news_unread_badge() -> void:
	_news_unread_badge = null
	_news_unread_label = null
	var news_btn: Button = _win_buttons.get("news", null) as Button
	if news_btn == null or not is_instance_valid(news_btn):
		return
	var old: Node = news_btn.get_node_or_null("NewsUnreadBadge")
	if old != null:
		news_btn.remove_child(old)
		old.queue_free()
	var pill := _W.panel(
		null, _W.sb(Color("#8E2118", 0.96), Color("#E8C87A"), 1, 7, 4.0, 0.0), "NewsUnreadBadge"
	)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pill.offset_right = -2
	pill.offset_top = 2
	pill.offset_left = -24
	pill.offset_bottom = 17
	pill.visible = false
	var lbl := _W.lbl(pill, "", 9, Color("#FFF7E4"), false, &"", "NewsUnreadCount")
	_W.ctl(
		lbl,
		{"halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	news_btn.add_child(pill)
	_news_unread_badge = pill
	_news_unread_label = lbl
	_sync_news_unread_badge_visual()


func _sync_news_unread_badge_visual() -> void:
	if _news_unread_badge == null or not is_instance_valid(_news_unread_badge):
		return
	var show: bool = _news_unread_count > 0
	_news_unread_badge.visible = show
	if _news_unread_label != null and is_instance_valid(_news_unread_label):
		_news_unread_label.text = "9+" if _news_unread_count > 9 else (str(_news_unread_count) if show else "")
	var news_btn: Button = _win_buttons.get("news", null) as Button
	if news_btn != null and is_instance_valid(news_btn):
		if show:
			TooltipLayer.set_tip(news_btn, _t("ui.news.unread_badge_tip", {"p0": _news_unread_count}))
		else:
			TooltipLayer.set_tip(news_btn, _t("ui.news.tin_giang_ho_bi_su"))


## Returns the current count of unseen World News entries tracked on the HUD rail badge.
func news_unread_count() -> int:
	return _news_unread_count


func _refresh_news_unread_badge() -> void:
	if session == null or _busy():
		_news_unread_count = 0
		_sync_news_unread_badge_visual()
		return
	var wk: String = _world_key()
	var items: Array = Array(GameQuery.event_news(session, 250).get("news", []))
	if _news_seen_world_key != wk:
		_news_seen_world_key = wk
		_news_seen_ids.clear()
		for raw in items:
			if raw is Dictionary:
				var eid0: String = str((raw as Dictionary).get("id", "")).strip_edges()
				if eid0 != "":
					_news_seen_ids[eid0] = true
		_news_unread_count = 0
		_sync_news_unread_badge_visual()
		return
	if _win.visible and _win.current_kind() == "news":
		for raw in items:
			if raw is Dictionary:
				var eid_open: String = str((raw as Dictionary).get("id", "")).strip_edges()
				if eid_open != "":
					_news_seen_ids[eid_open] = true
		_news_unread_count = 0
		_sync_news_unread_badge_visual()
		return
	var unread_map: Dictionary = _NewsWindow.compute_unread_ids(items, _news_seen_ids)
	_news_unread_count = unread_map.size()
	_sync_news_unread_badge_visual()


func _on_news_window_opened() -> void:
	if session == null or _busy():
		return
	var items: Array = Array(GameQuery.event_news(session, 250).get("news", []))
	var wk: String = _world_key()
	var unread_map: Dictionary = {}
	if _news_seen_world_key == wk:
		unread_map = _NewsWindow.compute_unread_ids(items, _news_seen_ids)
	else:
		_news_seen_world_key = wk
		_news_seen_ids.clear()
	var nw: Control = _win.window("news")
	if nw != null and is_instance_valid(nw) and nw.has_method("set_unread_ids"):
		nw.call("set_unread_ids", unread_map)
		if not unread_map.is_empty() and nw is GameWindow and not (nw as GameWindow).view.is_empty():
			(nw as GameWindow).show_view((nw as GameWindow).view, "", (nw as GameWindow).locked)
	for raw in items:
		if raw is Dictionary:
			var eid: String = str((raw as Dictionary).get("id", "")).strip_edges()
			if eid != "":
				_news_seen_ids[eid] = true
	_news_unread_count = 0
	_sync_news_unread_badge_visual()


func _attach_news_gp_links() -> void:
	if session == null or _busy() or not _win.visible or _win.current_kind() != "news":
		return
	var nw: Control = _win.current()
	if nw == null or not is_instance_valid(nw):
		return
	var news_rows: Array = (
		Array((nw as GameWindow).view.get("news", []))
		if (nw is GameWindow and not (nw as GameWindow).view.is_empty())
		else Array(GameQuery.event_news(session, 250).get("news", []))
	)
	for raw_n in news_rows:
		if not (raw_n is Dictionary) or _gp_event_type(raw_n as Dictionary) == "":
			continue
		var ev: Dictionary = raw_n as Dictionary
		var eid: String = str(ev.get("id", ""))
		if eid == "":
			continue
		var card: Control = nw.find_child("News_" + eid, true, false) as Control
		if card == null or card.get_child_count() == 0:
			continue
		var col: VBoxContainer = _find_news_card_body_col(card)
		if col == null:
			continue
		var old_btn: Node = col.get_node_or_null("GpChronicleJump")
		if old_btn != null:
			col.remove_child(old_btn)
			old_btn.queue_free()
		var jump_txt: String = _t(
			"ui.hud.gp.jump_abode" if _gp_event_holder_kind(ev) == "player" else "ui.hud.gp.jump_works"
		)
		var ev_copy: Dictionary = _normalize_gp_event(ev)
		var lb := _W.link(
			col,
			jump_txt + " ›",
			func(): jump_to_great_project(ev_copy),
			"GpChronicleJump",
			{"id": "news_gp:" + eid, "title": jump_txt, "summary": _loc().render_chronicle(ev_copy)}
		)
		lb.focus_mode = Control.FOCUS_ALL


func _reset_gp_fixture(hide_banner: bool = true) -> void:
	_apply_accessibility(true, false)
	_hint_banner.clear_hint()
	_toast_stack.clear_all()
	if hide_banner:
		_tips.close_all()
		_gp_banner.visible = false
		_gp_banner_active = {}
		_gp_banner_queue.clear()


## Display-only screenshot fixture for `great-projects-map-far-*.png` (AC-HUD-GP-01, 02, 05, 06).
func _setup_gp_map_far_fixture() -> void:
	_reset_gp_fixture(false)
	_map.zoom_fit()
	var items: Array = GameQuery.map_great_projects(session)
	var found_39: Dictionary = {}
	for i in items.size():
		var gp: Dictionary = items[i] as Dictionary
		if int(gp.get("continent_id", -1)) == 39:
			gp.merge(
				{
					"stage": 5,
					"max_stages": 5,
					"effective_stage": 5,
					"refinement": 2,
					"standing_state": "intact",
					"far_map_emblem_active": true,
					"show_far_emblem": true,
					"is_patron": true,
					"stage_sprite_key": "tu_linh_dai_tran_39_5.png",
					"has_custom_stage_art": true
				},
				true
			)
			found_39 = gp.duplicate(true)
			items[i] = gp
			break
	_map.set_great_projects(items)
	if not found_39.is_empty():
		_gp_banner_queue.clear()
		_gp_banner_active = {}
		ingest_great_project_events(
			[
				{
					"type": "great_project_completed",
					"text_key": "history.great_project_completed",
					"text_params":
					{
						"place_id": str(found_39.get("place_id", "")),
						"place_name": str(found_39.get("place_name", "Tử Điện Thành")),
						"province_id": str(found_39.get("province_id", "")),
						"kind": "tu_linh_dai_tran",
						"project_name": _t("gp.kind.tu_linh_dai_tran.name"),
						"holder_kind": "sect",
						"stage": 5,
						"max_stages": 5,
						"refinement": 2,
						"is_patron": true
					}
				}
			]
		)
		_hint_banner.clear_hint()
		_layout_bottom_toolbar()
		var emb_ctl: Control = _map.far_emblem_control(str(found_39.get("place_id", "")))
		if emb_ctl != null and emb_ctl.visible:
			_on_map_tooltip_requested(emb_ctl)


func _gp_near_mock_item(p: Dictionary, kind: String, stage: int, max_s: int, eff_s: int, state: String) -> Dictionary:
	var nk: String = "gp.kind.%s.name" % kind
	var hk: String = "gp.kind.%s.name_han" % kind
	return {
		"place_id": str(p.id),
		"continent_id": int(p.get("continent_id", -1)),
		"province_id": str(p.get("province_id", "")),
		"place_name": str(p.get("name", p.id)),
		"kind": kind,
		"name": _t(nk),
		"name_key": nk,
		"name_han": _t(hk),
		"name_han_key": hk,
		"stage": stage,
		"max_stages": max_s,
		"refinement": 0,
		"effective_stage": eff_s,
		"standing_state": state,
		"work_phase": "idle",
		"work_mode": "none",
		"seasons_left": 0,
		"unpaid_seasons": 0,
		"holder_id": "",
		"holder_kind": "sect",
		"holder_name": str(p.get("holder_name", "")),
		"is_patron": false,
		"stage_sprite_key": "",
		"has_custom_stage_art": false,
		"far_map_emblem_active": false,
		"show_far_emblem": false,
		"perk_name": "gp.kind.%s.perk_name" % kind,
		"perk_desc": "gp.kind.%s.perk_desc" % kind,
		"tile": Array(p.get("tile", [])).duplicate(),
		"size_tiles": 0.0
	}


## Display-only screenshot fixture for `great-projects-map-near-*.png` (AC-HUD-GP-03, 04, 06).
func _setup_gp_map_near_fixture() -> void:
	_reset_gp_fixture(true)
	var items: Array = GameQuery.map_great_projects(session)
	var gp_pids: Dictionary = {}
	for i in items.size():
		var gp: Dictionary = items[i] as Dictionary
		var cid: int = int(gp.get("continent_id", -1))
		gp_pids[str(gp.get("place_id", ""))] = true
		if cid == 12:
			gp.merge(
				{
					"stage": 2,
					"max_stages": 3,
					"standing_state": "intact",
					"work_phase": "building",
					"work_mode": "stage",
					"seasons_left": 3,
					"stage_sprite_key": "dan_lo_12_2.png",
					"has_custom_stage_art": true
				},
				true
			)
		elif cid == 47:
			gp.merge(
				{
					"stage": 3,
					"max_stages": 4,
					"standing_state": "unpaid",
					"unpaid_seasons": 2,
					"work_phase": "idle",
					"stage_sprite_key": "thuong_hoi_quan_47_3.png",
					"has_custom_stage_art": true
				},
				true
			)
		items[i] = gp
	var near_candidates: Array = []
	for p in _known_cache:
		var pid: String = str(p.get("id", ""))
		if gp_pids.has(pid) or not p.has("tile"):
			continue
		var dist: float = Vector2(int(p.tile[0]), int(p.tile[1])).distance_to(Vector2(250.0, 72.0))
		if dist >= 6.0 and dist <= 34.0:
			near_candidates.append({"p": p, "d": dist})
	near_candidates.sort_custom(func(a, b): return float(a.d) < float(b.d))
	if near_candidates.size() >= 1:
		items.append(_gp_near_mock_item(near_candidates[0].p, "linh_dien", 2, 3, 2, "intact"))
	if near_candidates.size() >= 2:
		items.append(_gp_near_mock_item(near_candidates[1].p, "ho_thanh_dai_tran", 2, 4, 1, "damaged"))
	_map.set_region_zoom(true, Vector2(250.0, 74.0))
	_map.zoom_by(12.0 / _map.tile_scale())
	_map.set_great_projects(items)
	_hint_banner.clear_hint()
	_layout_bottom_toolbar()


## Display-only screenshot fixture for `great-projects-province-*.png`.
func _setup_gp_province_fixture() -> void:
	_reset_gp_fixture(true)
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
	pv.merge(
		{
			"id": prov_num,
			"key": str(pv.get("key", "prov_p39")),
			"kind": "settlement",
			"seat_kind": "city",
			"name": str(pv.get("name", "Tử Điện")),
			"name_han": str(pv.get("name_han", "紫電")),
			"gloss": str(pv.get("gloss", "Purple Lightning")),
			"region_name": str(pv.get("region_name", "Tĩnh Lưu")),
			"holder_name": str(pv.get("holder_name", "Lạc Hà Tông")),
			"art_order": [39],
			"orders":
			[
				{
					"kind": "market_hall",
					"name": "Market hall",
					"level": 3,
					"cost": 800,
					"repair": false,
					"affordable": true
				}
			]
		},
		true
	)
	if str(pv.get("lore", "")) == "":
		pv["lore"] = "Thunder-lit plateau city crowned by an ancient gathering formation."
	var st: Dictionary = Dictionary(pv.get("stats", {})).duplicate(true)
	st.merge(
		{
			"population": 14.2,
			"capacity": 18.0,
			"main_good": str(st.get("main_good", "herb2")),
			"secondary_goods": Array(st.get("secondary_goods", ["ore2"])),
			"buildings":
			[
				{"kind": "road", "name": "Road", "level": 3, "state": "active"},
				{"kind": "road", "name": "Road", "level": 3, "state": "active"},
				{"kind": "market_hall", "name": "Market hall", "level": 2, "state": "active"},
				{"kind": "granary", "name": "Granary", "level": 2, "state": "active"},
				{"kind": "alchemy_hall", "name": "Alchemy hall", "level": 2, "state": "active"},
				{"kind": "talisman_hall", "name": "Talisman hall", "level": 1, "state": "active"}
			],
			"slots": 7,
			"infrastructure": 880,
			"infra_old": 120,
			"usage": 720,
			"access": 0.92,
			"development": 19,
			"density": 1.84,
			"states": ["normal"]
		},
		true
	)
	pv["stats"] = st
	var pid39: String = str(Dictionary(pv.get("place_ids", {})).get("39", "pl_39"))
	var hname: String = str(pv.get("holder_name", "Lạc Hà Tông"))
	pv["great_projects"] = [
		{
			"place_id": pid39,
			"continent_id": 39,
			"place_name": "Tử Điện Thành",
			"place_name_key": "place.39",
			"province_id": "v39",
			"kind": "tu_linh_dai_tran",
			"name": "Great Gathering Array",
			"name_key": "gp.kind.tu_linh_dai_tran.name",
			"name_han": "Tụ Linh Đại Trận",
			"name_han_key": "gp.kind.tu_linh_dai_tran.name_han",
			"maintenance": "upkept",
			"candidate_kinds": [],
			"holder_id": "sect_lac_ha",
			"holder_kind": "sect",
			"holder_name": hname,
			"holder_label_key": "ui.abode.monument.holder_sect_seat",
			"is_own_sect_holder": true,
			"province_project_busy": false,
			"stage": 4,
			"max_stages": 5,
			"refinement": 0,
			"effective_stage": 4,
			"standing_state": "intact",
			"unpaid_seasons": 0,
			"ruin_seasons": 4,
			"damaged_stage": 0,
			"work_phase": "funding",
			"work_mode": "stage",
			"seasons_left": 6,
			"work_paused_unpaid": false,
			"target_cost": 72600,
			"pool_lt": 28500,
			"rem_lt": 44100,
			"npc_alloc": 2611,
			"est_seasons_left": 17,
			"player_pledged_total": 4500,
			"player_pledged_stage": 4500,
			"is_patron": false,
			"patron_needed_lt": 10000,
			"patron_lt_abs": 10000,
			"patron_threshold_frac": 0.25,
			"min_pledge": 100,
			"max_pledge": 15000,
			"player_linh_thach": 15000,
			"player_st": 20.0,
			"gp_cp_per_lt": 0.5,
			"gp_st_lt_unit": 1000,
			"gp_st_cap_season": 10,
			"gp_st_raw_used": 0,
			"look_only_locked": false,
			"can_pledge": true,
			"pledge_refusal_reason": "",
			"can_start_work": false,
			"start_work_modes": [],
			"next_work": null,
			"start_work_refusal_reason": "",
			"lever_breakdowns":
			[
				{
					"label_key": "gp.lever.density_d2u",
					"value_text": "+0.48",
					"breakdown":
					{
						"total": 0.48,
						"steps":
						[
							{"op": "=", "label": "Base per stage", "value": 0.12, "after": 0.12},
							{"op": "x", "label": "Stage 4", "value": 4.0, "after": 0.48}
						]
					}
				}
			],
			"perk_unlocked": false,
			"perk_status": "locked",
			"perk_name": "gp.kind.tu_linh_dai_tran.perk_name",
			"perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
			"perk_access_class": "active",
			"perk_breakdown":
			{"total": 2.10, "steps": [{"op": "=", "label": "Cap lift target", "value": 2.10, "after": 2.10}]},
			"upkeep_season": 1402,
			"upkeep_cash": 701,
			"upkeep_kind": 701,
			"upkeep_breakdown":
			{
				"total": 1402.0,
				"steps":
				[
					{"op": "=", "label": "Base cost", "value": 280400.0, "after": 280400.0},
					{"op": "x", "label": "Upkeep 0.5%", "value": 0.005, "after": 1402.0}
				]
			},
			"setback_breakdown": {"total": 0.0, "steps": []},
			"stage_sprite_key": "tu_linh_dai_tran_39_4.png",
			"has_custom_stage_art": true,
			"far_map_emblem_active": false
		}
	]
	pv["great_project_access"] = {
		pid39:
		{
			"has_active_perk": true,
			"place_id": pid39,
			"kind": "tu_linh_dai_tran",
			"perk_name": "gp.kind.tu_linh_dai_tran.perk_name",
			"perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
			"perk_cadence": "yearly_array",
			"standing_state": "intact",
			"perk_active": true,
			"access_status": "free_member",
			"access_fee": 0,
			"holder_name": hname,
			"fee_breakdown": {"total": 0.0, "steps": []},
			"perk_breakdown":
			{"total": 0.714, "steps": [{"op": "=", "label": "Upkeep mult", "value": 0.714, "after": 0.714}]},
			"pass_enabled": true,
			"auto_paused": false,
			"auto_pause_reason": "",
			"can_toggle": true,
			"toggle_refusal_reason": ""
		}
	}
	_win.open_view("provinces", pv, "overview", _end_turn)
	if _province != null:
		_province.set_works_wing_open(true)
	_win.sync_width()
	_hint_banner.clear_hint()
	_layout_bottom_toolbar()


## Display-only screenshot fixture for `great-projects-abode-*.png`.
func _setup_gp_abode_fixture() -> void:
	_reset_gp_fixture(true)
	var v_ab: Dictionary = AbodeScreen.sample_view()
	v_ab.merge({"grade": 3, "slots": 3, "used": 3}, true)
	var works_arr: Array = Array(v_ab.get("works", [])).duplicate(true)
	if works_arr.size() >= 2 and works_arr[1] is Dictionary:
		var w1: Dictionary = works_arr[1] as Dictionary
		w1["gp_upkeep_cut"] = {
			"active": true,
			"multiplier": 0.714,
			"refinement": 1,
			"access_kind": "outsider_pass",
			"access_status": "outsider_fee",
			"access_fee": 675,
			"toggle_eligible": true,
			"toggle_enabled": false,
			"auto_paused": true,
			"auto_paused_reason_key": "gp.refusal.insufficient_stones",
			"breakdown":
			{
				"total": 0.714,
				"steps":
				[
					{"op": "=", "label": "Base", "value": 1.0, "after": 1.0},
					{"op": "x", "label": "Qi Spiral Convergence ×1/(1+0.20(1+1))", "value": 0.714, "after": 0.714}
				]
			}
		}
		works_arr[1] = w1
	v_ab["works"] = works_arr
	v_ab["great_project"] = {
		"ok": true,
		"has_home": true,
		"home_kind": "abode",
		"here": true,
		"away_locked": false,
		"look_only_locked": false,
		"unlocked": false,
		"is_founded_sect_seat": false,
		"grade_drop_parity_active": true,
		"tho_cut": 0.30,
		"province_project_busy": false,
		"record":
		{
			"place_id": "pl_fix",
			"continent_id": 2,
			"place_name": "Thanh Phong Cốc",
			"kind": "dan_lo",
			"name": "Great Furnace",
			"name_key": "gp.kind.dan_lo.name",
			"name_han": "Đan Lô",
			"name_han_key": "gp.kind.dan_lo.name_han",
			"maintenance": "upkept",
			"holder_kind": "player",
			"holder_id": "player:p1",
			"holder_name": "Own Ground",
			"stage": 2,
			"max_stages": 3,
			"refinement": 0,
			"effective_stage": 2,
			"standing_state": "intact",
			"unpaid_seasons": 0,
			"ruin_seasons": 4,
			"damaged_stage": 0,
			"work_phase": "idle",
			"work_mode": "",
			"seasons_left": 0,
			"work_paused_unpaid": false,
			"upkeep_season": 338,
			"upkeep_cash": 169,
			"upkeep_kind": 169,
			"tho_cut": 0.30,
			"upkeep_breakdown":
			{
				"total": 338.0,
				"steps":
				[
					{"op": "=", "label": "Stage 2 base upkeep", "value": 483.0, "after": 483.0},
					{"op": "x", "label": "Earth (Thổ) affinity -30%", "pct": -30.0, "value": 0.70, "after": 338.0}
				]
			},
			"lever_breakdowns":
			[
				{
					"label_key": "gp.lever.seat_craft_divider",
					"value_text": "+12%",
					"breakdown":
					{
						"total": 12.0,
						"steps":
						[
							{"op": "=", "label": "Base per stage", "value": 6.0, "after": 6.0},
							{"op": "x", "label": "Stage 2", "value": 2.0, "after": 12.0}
						]
					}
				}
			],
			"perk_unlocked": false,
			"perk_status": "locked",
			"perk_name": "gp.kind.dan_lo.perk_name",
			"perk_desc": "gp.kind.dan_lo.perk_desc",
			"perk_breakdown": {"total": 1.0, "steps": []},
			"setback_breakdown": {"total": 0.0, "steps": []},
			"next_work":
			{
				"work_mode": "stage",
				"target_step": 3,
				"target_cost": 32000,
				"seasons": 3,
				"cost_breakdown":
				{"total": 32000, "steps": [{"op": "=", "label": "Stage 3 cost", "value": 32000, "after": 32000}]},
				"ok": true,
				"reason_key": ""
			}
		}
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
		_abode_screen.scroll.scroll_vertical = (
			maxi(min_scroll_for_card, int(sec_node.get_global_rect().position.y - body_top) - 8)
			if sec_node != null
			else min_scroll_for_card
		)
	elif _abode_screen.has_method("jump_to"):
		_abode_screen.jump_to("monument")
