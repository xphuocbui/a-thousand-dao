class_name TurnController
extends RefCounted
## The Civ-style season turn on the UI side (design/ux/hud.md, HUD Philosophy rule 1 and The turn): the player picks
## one season focus, then End turn resolves it. Greybox: Cultivate, Explore here, a Mission here, and Travel to a
## known place.
##
## It does not change the session code: End turn calls the session's existing timed command for the focus
## (`cultivate(1)`, `explore()`, `mission()` or `travel(dest)`), which passes the season itself. The session is
## injected and only needs `has_pending_event()`, those four commands and a `player` with `location_id`, so tests use
## a fake.
##
## Usage:
## [codeblock]
## var tc := TurnController.new(session)
## tc.choose_travel("l52", "Lạc Hà Thành")
## if tc.gate().ok: var r := tc.end_turn()
## [/codeblock]

const FOCUS_CULTIVATE := "cultivate"
const FOCUS_TRAVEL := "travel"
const FOCUS_EXPLORE := "explore"
const FOCUS_MISSION := "mission"
const FOCUS_DRAW_TALISMAN := "draw_talisman"
const FOCUS_CLOSED_DOOR := "closed_door"
const FOCUS_RETREAT_UNTIL_RIPE := "retreat_until_ripe"

## Observer Clock speed identifiers (`ADR-0017` §3, `assets/data/observer_mode.json`).
const OBSERVER_SPEED_PAUSE := "pause"
const OBSERVER_SPEED_STEP := "step"
const OBSERVER_SPEED_1X := "1x"
const OBSERVER_SPEED_4X := "4x"
const OBSERVER_SPEED_10X := "10x"
const OBSERVER_RUN_SPEEDS := [OBSERVER_SPEED_1X, OBSERVER_SPEED_4X, OBSERVER_SPEED_10X]
const OBSERVER_ALL_SPEEDS := [
	OBSERVER_SPEED_PAUSE, OBSERVER_SPEED_STEP, OBSERVER_SPEED_1X, OBSERVER_SPEED_4X, OBSERVER_SPEED_10X
]

## Emitted on the main thread when an off-thread `observer_step()` finishes with an immutable snapshot.
signal observer_frame_ready(snapshot: Dictionary)
## Emitted whenever [member observer_speed] changes (including immediate `<= 16 ms` Pause latch).
signal observer_speed_changed(speed_id: String)
## Emitted when coalesced Auto-Pause or `Run Until...` halts the Observer Clock with its banner payload.
signal observer_auto_paused(banner_payload: Dictionary)
## Emitted when an accelerated span (`>= 4x`, `>= recap_min_seasons`) ends and produces a top-N digest.
signal observer_recap_ready(recap: Dictionary)
## Emitted when wall-time (`600 s`) or manual-pause (`>= 20` seasons) Observer autosave is due.
signal observer_autosave_due(reason: String)

var _session: Object
## The chosen focus (FOCUS_*).
var focus: String = FOCUS_CULTIVATE
## Travel's destination place id ("" for other focuses).
var destination_id: String = ""
## Travel's destination name, for labels.
var destination_name: String = ""
## True when Travel uses the lower-hazard Safest Roads posture (false = Fastest).
var travel_safe_roads: bool = false
## UI-owned parameters for [constant FOCUS_DRAW_TALISMAN] (zero GameSession write until End turn; ADR-0007).
var draw_talisman_params: Dictionary = {}
## Display name for the armed draw_talisman template.
var draw_talisman_label: String = ""
## Target years for [constant FOCUS_CLOSED_DOOR].
var closed_door_years: int = 5
## Target recipe id for [constant FOCUS_RETREAT_UNTIL_RIPE] ("" = next breakthrough pill).
var retreat_recipe_id: String = ""
## Display label for [constant FOCUS_RETREAT_UNTIL_RIPE].
var retreat_recipe_label: String = ""
## Set by the screen while a Z7 window (summary, event card) is open: the gate refuses End turn then.
var window_open: bool = false
## Set by the screen while a full-screen overlay (e.g. Đạo Đồ, Abode) is open (hud.md:544).
var full_screen_open: bool = false
## Set by the screen while the game menu is open (hud.md:545).
var menu_open: bool = false
## Set by the screen while a fight or Heavenly Tribulation runs (hud.md:544).
var fight_running: bool = false
## Set by the screen while a season resolves on the worker thread.
var resolving: bool = false
## Set by the screen while a stepped multi-season command runs (hud.md:548, ADR-0006 Decision 6).
var multi_run_active: bool = false
## Set by the screen while the post-turn sequence (banner, summary, queued Z7 windows) is unfinished (hud.md:546).
var post_turn_pending: bool = false
## Remaining end-turn cooldown in seconds since the last inhibitor cleared (hud.md:547; default 0.5 s when armed).
var end_turn_cooldown_left: float = 0.0
## Non-empty while a "Check focus" stop requires player confirmation before ending the turn (hud.md:548, 589).
var check_focus_reason: String = ""
## Alert id that triggered [member check_focus_reason] ("" for risk/bottleneck/lifespan stops).
var check_focus_alert_id: String = ""
## Non-blocking reminder alerts for Z5 reminder pip (`escalate_seasons == 0`, hud.md:255, 592).
var reminder_alerts: Array = []
## True while the focus preview is still computing (hud.md:549: refused with "Checking focus…", never queued).
var checking_preview: bool = false
## Non-empty when the chosen focus cannot legally run this season (can_do == false).
var focus_can_do_reason: String = ""
## The note shown after a fallback to Cultivate ("" when none).
var fallback_note: String = ""
## Remaining season focus yield percentage (100 when untouched; lowered by timed NPC interactions per GDD Rule 4).
var focus_yield_pct: int = 100

## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

## Desired Observer Clock speed (`"pause" | "step" | "1x" | "4x" | "10x"`, `ADR-0017` §3).
var observer_speed: String = OBSERVER_SPEED_PAUSE
## Last non-pause running speed (`"1x" | "4x" | "10x"`), restored on Resume and persisted via `ADR-0007`.
var observer_last_run_speed: String = OBSERVER_SPEED_1X
## True while continuous Observer playback (`1x`/`4x`/`10x`) or a single `step` is active.
var observer_running: bool = false
## Read-only UI auto-pause preferences (15-sub-key `ADR-0007` map) forwarded into `observer_step()`.
var observer_auto_pause_prefs: Dictionary = {}
## Optional active `"Run Until..."` stop predicate (`{kind, ...}`), capped at [member observer_run_until_max_seasons].
var observer_run_until: Dictionary = {}
## True while a read-only `GameQuery` open is pending; defers the next Observer tick dispatch cleanly.
var observer_query_pending: bool = false
## Formula A base inter-tick intervals in milliseconds (`assets/data/observer_mode.json` `"clock.base_interval_ms"`).
var observer_base_interval_ms: Dictionary = {"1x": 1200, "4x": 300, "10x": 0}
## Formula A minimum main-thread UI frame gap in milliseconds (`assets/data/observer_mode.json`).
var observer_min_ui_frame_gap_ms: int = 16
## Wall-time rolling autosave interval in seconds for Observer playback (`observer_mode.json`: `600`).
var observer_autosave_interval_sec: float = 600.0
## Minimum seasons elapsed since last autosave to trigger an autosave on manual Pause (`observer_mode.json`: `20`).
var observer_manual_pause_autosave_seasons: int = 20
## Safety cap on seasons for `"Run Until..."` (`observer_mode.json`: `40`).
var observer_run_until_max_seasons: int = 40
## Minimum seasons elapsed at `>= 4x` before emitting a Fast-Forward Recap (`observer_mode.json`: `4`).
var observer_recap_min_seasons: int = 4
## Maximum highlighted entries included in a Fast-Forward Recap (`observer_mode.json`: `10`).
var observer_recap_top_n: int = 10
## Completed Observer seasons elapsed since the last completed autosave.
var observer_seasons_since_autosave: int = 0
## Wall-clock timestamp (`msec`) of the last Observer autosave (or playback start).
var observer_last_autosave_msec: int = 0
## Optional monotonic millisecond clock override (`func() -> int`) for deterministic unit tests.
var observer_clock_msec: Callable = Callable()

var _observer_job: BackgroundCall = null
var _observer_tick_started_msec: int = 0
var _observer_wait_left_ms: float = 0.0
var _observer_step_pending: bool = false
var _observer_last_dispatch_speed: String = OBSERVER_SPEED_PAUSE
var _observer_last_snapshot: Dictionary = {}
var _observer_last_tick_elapsed_ms: int = 0
var _observer_last_wait_ms: int = 0
var _pending_manual_pause_autosave: bool = false
var _recap_active: bool = false
var _recap_from_season: int = -1
var _recap_to_season: int = -1
var _recap_seasons_count: int = 0
var _recap_entries: Array = []


func _init(session: Object, loc_service: Loc = null) -> void:
	_session = session
	loc = loc_service


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


## Arms the post-inhibitor End-turn cooldown (hud.md:547, MP-11 trimmed default 0.25 s).
func arm_cooldown(seconds: float = 0.25) -> void:
	end_turn_cooldown_left = maxf(0.0, seconds)


## Classifies whether a completed season turn is "quiet" (routine cultivation/travel step with no
## event, milestone, warning, bottleneck, death, achievement, Great Project event, or fallback; MP-11).
## Pure helper: reads only [param result] and caller flags.
static func is_quiet_season_result(
	result: Dictionary,
	has_pending_blocker: bool,
	has_gp_events: bool,
	fallback_note: String = "",
	earned_achievements: int = 0
) -> bool:
	if not bool(result.get("ok", false)):
		return false
	if has_pending_blocker or has_gp_events or fallback_note != "" or earned_achievements > 0:
		return false
	if bool(result.get("bottleneck", false)) or bool(result.get("died", false)):
		return false
	if int(result.get("stages_gained", 0)) > 0:
		return false
	const NOTABLE_META_KINDS := [
		"warning",
		"wound",
		"lifespan",
		"breakthrough",
		"minor_stage_up",
		"death",
		"bottleneck",
		"failure",
		"milestone",
		"event",
		"notice",
	]
	for raw_m in Array(result.get("line_meta", [])):
		var m_kind: String = ""
		if raw_m is Dictionary:
			m_kind = str((raw_m as Dictionary).get("kind", "")).strip_edges().to_lower()
		else:
			m_kind = str(raw_m).strip_edges().to_lower()
		if m_kind in NOTABLE_META_KINDS:
			return false
	const NOTABLE_EVENT_KINDS := [
		"breakthrough",
		"minor_stage_up",
		"realm_up",
		"life_ended",
		"death",
		"tribulation",
		"achievement",
		"milestone",
		"way_glimpse",
		"pill_brewed",
		"phu_bao_sealed",
		"combat",
		"wound",
		"lifespan",
		"warning",
	]
	for raw_ev in Array(result.get("events", [])):
		if raw_ev is Dictionary:
			var ev_kind: String = str((raw_ev as Dictionary).get("kind", "")).strip_edges().to_lower()
			if ev_kind in NOTABLE_EVENT_KINDS:
				return false
	# Legacy English/Vietnamese substring safety net for callers without structured line_meta/events
	for raw_ln in Array(result.get("lines", [])):
		var low: String = str(raw_ln).to_lower()
		if (
			low.contains("*** event")
			or low.contains("bình cảnh")
			or low.contains("!!!")
			or low.contains("wounded")
			or low.contains("breakthrough")
			or low.contains("died")
			or low.contains("lifespan")
			or low.contains("warning")
		):
			return false
	return true


## Advances the post-inhibitor End-turn cooldown by [param delta] seconds.
func tick_cooldown(delta: float) -> void:
	if end_turn_cooldown_left > 0.0:
		end_turn_cooldown_left = maxf(0.0, end_turn_cooldown_left - maxf(0.0, delta))


## Updates the current season's focus yield percentage (read from GameQuery.season_focus_yield by the screen).
func set_focus_yield(pct: int) -> void:
	focus_yield_pct = clampi(pct, 0, 100)


## Short focus-tax note when timed interactions spent part of the season ("" at 100% yield).
func focus_yield_note() -> String:
	if focus_yield_pct >= 100:
		return ""
	return _t("ui.turn.yield_pct", {"pct": focus_yield_pct}, "{pct}% yield")


## Sets the focus to Cultivate.
func choose_cultivate() -> void:
	focus = FOCUS_CULTIVATE
	destination_id = ""
	destination_name = ""
	draw_talisman_params = {}
	draw_talisman_label = ""
	fallback_note = ""
	focus_can_do_reason = ""


## Sets the focus to exploring the current place.
func choose_explore() -> void:
	choose_cultivate()
	focus = FOCUS_EXPLORE


## Sets the focus to a mission at the current place (a sect headquarters or a place with bounties).
func choose_mission() -> void:
	choose_cultivate()
	focus = FOCUS_MISSION


## Sets the focus to Travel towards [param place_id] (named [param place_name]).
func choose_travel(place_id: String, place_name: String) -> void:
	focus = FOCUS_TRAVEL
	destination_id = place_id
	destination_name = place_name
	draw_talisman_params = {}
	draw_talisman_label = ""
	retreat_recipe_id = ""
	retreat_recipe_label = ""
	fallback_note = ""
	focus_can_do_reason = ""


## Sets the focus to multi-season Closed-Door Cultivation for [param years].
func choose_closed_door(years: int = 5) -> void:
	choose_cultivate()
	focus = FOCUS_CLOSED_DOOR
	closed_door_years = maxi(1, years)


## Sets the focus to multi-season Retreat Until Ripe for [param recipe_id].
func choose_retreat_until_ripe(recipe_id: String = "", label: String = "") -> void:
	choose_cultivate()
	focus = FOCUS_RETREAT_UNTIL_RIPE
	retreat_recipe_id = recipe_id
	retreat_recipe_label = label


## Number of active non-blocking Z5 reminders (`escalate_seasons == 0`).
func reminder_count() -> int:
	return reminder_alerts.size()


## Returns a clean localized display label for an internal blocker or turn action key
## (e.g. `"way_glimpse"` -> `"Glimpse of The Way"`), never exposing raw snake_case identifiers.
func action_label(action_id: String) -> String:
	var key_norm: String = action_id.strip_edges().to_lower()
	match key_norm:
		"way_glimpse":
			return _t("ui.turn.way_glimpse_waiting", {}, "Glimpse of The Way")
		"perk_pick":
			return _t("ui.turn.choose_destiny_perk", {}, "Choose Destiny Perk")
		"event":
			return _t("ui.turn.event_waiting", {}, "Event waiting")
		"mercy":
			return _t("ui.turn.mercy_waiting", {}, "Mercy waiting")
		"life_over":
			return _t("ui.turn.life_ended", {}, "Life ended")
		FOCUS_CULTIVATE:
			return _t("ui.turn.cultivate", {}, "Cultivate")
		FOCUS_EXPLORE:
			return _t("ui.turn.explore", {}, "Explore")
		FOCUS_MISSION:
			return _t("ui.turn.mission", {}, "Mission")
		FOCUS_TRAVEL:
			return (
				_t("ui.turn.travel_to", {"place": destination_name}, "Travel to {place}")
				if destination_name != ""
				else _t("ui.turn.travel", {}, "Travel")
			)
		FOCUS_DRAW_TALISMAN:
			return _t("ui.turn.draw_talisman", {"name": _t("ui.common.talisman", {}, "Talisman")}, "Draw {name}")
		FOCUS_CLOSED_DOOR:
			return _t("ui.turn.closed_door_years", {"years": closed_door_years}, "Closed door ({years}y)")
		FOCUS_RETREAT_UNTIL_RIPE:
			return _t("ui.turn.retreat_until_ripe", {}, "Retreat until ripe")
	if key_norm == "":
		return ""
	var words: PackedStringArray = key_norm.replace("_", " ").split(" ", false)
	for i in words.size():
		var w: String = words[i]
		if not w.is_empty():
			words[i] = w.substr(0, 1).to_upper() + w.substr(1)
	return " ".join(words)


## Tooltip payload for the Z5 non-blocking reminder pip (hud.md element 15).
func reminder_tooltip() -> Dictionary:
	if reminder_alerts.is_empty():
		return {}
	var lines: Array = []
	for raw_r in reminder_alerts:
		if raw_r is Dictionary:
			var rd: Dictionary = raw_r as Dictionary
			var rtxt: String = str(rd.get("text", "")).strip_edges()
			if rtxt == "":
				rtxt = action_label(str(rd.get("action", "")))
			lines.append("• " + rtxt)
		else:
			lines.append("• " + str(raw_r))
	return {
		"id": "z5_reminder_pip",
		"title": _t("ui.turn.reminders", {"n": lines.size()}, "Reminders ({n})"),
		"fact": _t("ui.turn.reminders_fact", {}, "Non-blocking · does not stop End turn"),
		"summary": _t("ui.turn.reminders_summary", {}, "Optional opportunities or tasks waiting this season:"),
		"lines": lines,
	}


## Pure read-only check whether [param focus_kind] can legally run this season (zero session mutation).
## Returns `{ok: bool, reason: String}`. Refuses `"draw_talisman"` whenever remaining season focus
## yield is below 50% (`time-and-turn.md` Rule 9 Group 3) or `pending_blocker().kind != "none"`.
func can_do(focus_kind: String) -> Dictionary:
	if resolving:
		return {
			"ok": false, "code": "resolving", "reason": _t("ui.turn.season_resolving", {}, "The season is resolving.")
		}
	if multi_run_active:
		return {
			"ok": false,
			"code": "multi_run_active",
			"reason": _t("ui.turn.multi_run_active", {}, "A multi-season action is running.")
		}
	if _session_is_life_over():
		return {
			"ok": false, "code": "life_over", "reason": _t("ui.turn.life_ended_sentence", {}, "This life has ended.")
		}
	var blk: Dictionary = _session_pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind != "" and bkind != "none":
		var breason: String = str(blk.get("reason", ""))
		if breason == "":
			breason = _t("ui.turn.locked_blocking_decision", {}, "Locked while a blocking decision is waiting.")
		return {"ok": false, "code": "look_only_lock", "reason": breason}
	if focus_kind == FOCUS_DRAW_TALISMAN:
		var eff_pct: int = _effective_focus_yield_pct()
		if eff_pct < 50:
			return {
				"ok": false,
				"code": "focus_low",
				"reason":
				_t(
					"ui.turn.requires_50_pct_season",
					{"pct": eff_pct},
					"Requires at least 50% of the season remaining (currently {pct}%)"
				),
			}
	return {"ok": true, "code": "", "reason": ""}


## UI-owned season-focus selection for Draw Talismans (ADR-0006, ADR-0007).
## Leaves `GameSession.to_dict()` and `session.rng` byte-identical until Map `End turn` dispatches
## `draw_talisman(params)` off-thread via `BackgroundCall`. Returns true when armed, false if refused.
func choose_draw_talisman(params: Dictionary) -> bool:
	var chk: Dictionary = can_do(FOCUS_DRAW_TALISMAN)
	if not bool(chk.ok):
		return false
	var tpl: String = str(params.get("template_id", params.get("talisman_id", ""))).strip_edges()
	if tpl == "":
		return false
	focus = FOCUS_DRAW_TALISMAN
	destination_id = ""
	destination_name = ""
	draw_talisman_params = params.duplicate(true)
	draw_talisman_label = str(params.get("label", params.get("template_name", tpl)))
	fallback_note = ""
	focus_can_do_reason = ""
	return true


func _effective_focus_yield_pct() -> int:
	var pct: int = focus_yield_pct
	if not resolving and _session != null and _session is GameSession:
		var fy: Dictionary = GameQuery.season_focus_yield(_session as GameSession)
		pct = mini(pct, int(fy.get("pct", 100)))
	return clampi(pct, 0, 100)


## The End turn button's label for the current state (ADR-0006 Decision 6: checks [member resolving]
## first and reads nothing from the session while a worker job runs).
func button_label() -> String:
	if resolving or multi_run_active:
		return _t("ui.turn.the_world_turns", {}, "The world turns…")
	if _session_is_life_over():
		return _t("ui.turn.life_ended", {}, "Life ended")
	var bkind: String = str(_session_pending_blocker().get("kind", "none"))
	const BLOCKER_LABELS := {
		"life_over": ["ui.turn.life_ended", "Life ended"],
		"perk_pick": ["ui.turn.choose_destiny_perk", "Choose Destiny Perk"],
		"way_glimpse": ["ui.turn.way_glimpse_waiting", "Glimpse of The Way"],
		"event": ["ui.turn.event_waiting", "Event waiting"],
		"mercy": ["ui.turn.mercy_waiting", "Mercy waiting"],
	}
	if BLOCKER_LABELS.has(bkind):
		var sp: Array = BLOCKER_LABELS[bkind]
		return _t(sp[0], {}, sp[1])
	if check_focus_reason != "":
		return _t("ui.turn.check_focus_reason", {"reason": check_focus_reason}, "Check focus: {reason}")
	if checking_preview:
		return _t("ui.turn.checking_focus", {}, "Checking focus…")
	return _t("ui.turn.end_turn_with_focus", {"focus": focus_label()}, "End turn: {focus}")


## The focus as the selector shows it, including remaining yield when timed interactions taxed the season.
func focus_label() -> String:
	var base: String = _base_focus_label()
	return (
		_t("ui.turn.focus_with_yield", {"focus": base, "yield": focus_yield_note()}, "{focus} ({yield})")
		if focus_yield_pct < 100
		else base
	)


func _base_focus_label() -> String:
	match focus:
		FOCUS_TRAVEL:
			return _t("ui.turn.travel_to", {"place": destination_name}, "Travel to {place}")
		FOCUS_EXPLORE:
			return _t("ui.turn.explore", {}, "Explore")
		FOCUS_MISSION:
			return _t("ui.turn.mission", {}, "Mission")
		FOCUS_DRAW_TALISMAN:
			var nm: String = (
				draw_talisman_label
				if draw_talisman_label != ""
				else str(draw_talisman_params.get("template_id", _t("ui.common.talisman", {}, "Talisman")))
			)
			return _t("ui.turn.draw_talisman", {"name": nm}, "Draw {name}")
		FOCUS_CLOSED_DOOR:
			return _t("ui.turn.closed_door_years", {"years": closed_door_years}, "Closed door ({years}y)")
		FOCUS_RETREAT_UNTIL_RIPE:
			return (
				_t(
					"ui.turn.retreat_until_ripe_recipe",
					{"recipe": retreat_recipe_label},
					"Retreat until ripe ({recipe})"
				)
				if retreat_recipe_label != ""
				else _t("ui.turn.retreat_until_ripe", {}, "Retreat until ripe")
			)
	return _t("ui.turn.cultivate", {}, "Cultivate")


## The End turn gate (hud.md:544-549 & ADR-0006 Decision 6): returns {ok, blocker, reason}.
## Enforces every inhibitor in order and never reads the session while [member resolving] is true
## or accesses mutable session properties directly.
func gate() -> Dictionary:
	for chk in [
		[resolving, "resolving", "ui.turn.season_resolving", "The season is resolving."],
		[multi_run_active, "multi_run", "ui.turn.multi_run_active", "A multi-season action is running."],
		[fight_running, "fight", "ui.turn.fight_in_progress", "A fight or tribulation is in progress."],
		[post_turn_pending, "post_turn", "ui.turn.finish_summary_first", "Finish reviewing the turn summary first."],
		[end_turn_cooldown_left > 0.0, "cooldown", "ui.turn.too_soon_after_turn", "Too soon after the last turn."],
		[full_screen_open, "full_screen", "ui.turn.close_screen_first", "Close the open screen first."],
		[menu_open, "menu", "ui.turn.close_menu_first", "Close the game menu first."],
		[window_open, "window_open", "ui.turn.close_window_first", "Close the open window first."],
	]:
		if chk[0]:
			return {"ok": false, "blocker": chk[1], "reason": _t(chk[2], {}, chk[3])}
	if _session_is_life_over():
		return {
			"ok": false, "blocker": "life_over", "reason": _t("ui.turn.life_ended_sentence", {}, "This life has ended.")
		}
	var blk: Dictionary = _session_pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind != "" and bkind != "none":
		var breason: String = str(blk.get("reason", ""))
		if breason == "":
			const FALLBACK_REASONS := {
				"life_over": ["ui.turn.life_ended_sentence", "This life has ended."],
				"perk_pick": ["ui.turn.choose_perk_first", "Choose a Destiny Perk first."],
				"way_glimpse": ["ui.turn.way_glimpse_choose_first", "Choose a glimpse of The Way first."],
				"mercy": ["ui.turn.mercy_decision_waiting", "A mercy decision is waiting for your answer."],
			}
			var fr: Array = FALLBACK_REASONS.get(
				bkind, ["ui.turn.event_waiting_answer", "An event is waiting for your answer."]
			)
			breason = _t(fr[0], {}, fr[1])
		return {"ok": false, "blocker": bkind, "reason": breason}
	if check_focus_reason != "":
		return {
			"ok": false,
			"blocker": "check_focus",
			"reason": _t("ui.turn.check_focus_reason", {"reason": check_focus_reason}, "Check focus: {reason}")
		}
	if checking_preview:
		return {
			"ok": false, "blocker": "checking_preview", "reason": _t("ui.turn.checking_focus", {}, "Checking focus…")
		}
	if focus == FOCUS_TRAVEL and destination_id == "":
		return {
			"ok": false,
			"blocker": "can_do",
			"reason": _t("ui.turn.pick_destination", {}, "Pick a destination on the map.")
		}
	if focus == FOCUS_DRAW_TALISMAN:
		var dt_chk: Dictionary = can_do(FOCUS_DRAW_TALISMAN)
		if not bool(dt_chk.ok):
			return {"ok": false, "blocker": "can_do", "reason": str(dt_chk.reason)}
		if str(draw_talisman_params.get("template_id", draw_talisman_params.get("talisman_id", ""))) == "":
			return {
				"ok": false,
				"blocker": "can_do",
				"reason": _t("ui.turn.pick_talisman_design", {}, "Pick a talisman design first.")
			}
	if focus_can_do_reason != "":
		return {"ok": false, "blocker": "can_do", "reason": focus_can_do_reason}
	return {"ok": true, "blocker": "none", "reason": ""}


func _session_is_life_over() -> bool:
	var target: Object = _session
	if target == null:
		return false
	if target.has_method(&"is_life_over"):
		return bool(target.call(&"is_life_over"))
	return false


func _session_pending_blocker() -> Dictionary:
	var target: Object = _session
	if target == null:
		return {"kind": "none", "title": "", "reason": ""}
	if target.has_method(&"pending_blocker"):
		var raw: Variant = target.call(&"pending_blocker")
		if raw is Dictionary:
			return raw as Dictionary
	if _session.has_pending_event():
		return {
			"kind": "event",
			"title": "",
			"reason": _t("ui.turn.event_waiting_answer", {}, "An event is waiting for your answer.")
		}
	if target.has_method(&"has_pending_mercy") and bool(target.call(&"has_pending_mercy")):
		return {
			"kind": "mercy",
			"title": "",
			"reason": _t("ui.turn.mercy_decision_waiting", {}, "A mercy decision is waiting for your answer.")
		}
	return {"kind": "none", "title": "", "reason": ""}


## Runs the season for the chosen focus through the session's existing command, by GameSession.run so the result
## carries its events (ADR-0006 decision 7). Call it only when [method gate] is ok (on the worker thread from the
## screen). Returns the session's {ok, lines, events}.
func end_turn() -> Dictionary:
	match focus:
		FOCUS_TRAVEL:
			if travel_safe_roads:
				return _session.run(_session.travel.bind(destination_id, "ground", null, true))
			return _session.run(_session.travel.bind(destination_id))
		FOCUS_EXPLORE:
			return _session.run(_session.explore)
		FOCUS_MISSION:
			return _session.run(_session.mission)
		FOCUS_DRAW_TALISMAN:
			return _session.run(_session.draw_talisman.bind(draw_talisman_params.duplicate(true)))
		FOCUS_CLOSED_DOOR:
			return _session.run(_session.closed_door.bind(closed_door_years))
		FOCUS_RETREAT_UNTIL_RIPE:
			return _session.run(_session.retreat_until_ripe.bind(retreat_recipe_id, {}))
	return _session.run(_session.cultivate.bind(1))


## Applies the default-focus rule after a turn (The turn: Default focus): the focus carries over; a journey that has
## arrived (or could not start), and any other focus that could not be done, falls back to Cultivate, and
## [member fallback_note] names the old focus and why. Resets [member focus_yield_pct] to 100 ONLY when
## [code]result.ok == true[/code] (ADR-0006 Decision 6).
## [param here_id] is the player's place after the turn (the screen reads it with GameQuery: the controller reads no
## session state of its own, ADR-0006 decision 4).
func after_turn(result: Dictionary, here_id: String) -> void:
	fallback_note = ""  # a note is shown for the turn that made it, not carried into the next one
	var ok: bool = bool(result.get("ok", false))
	if ok:
		focus_yield_pct = 100
	if focus == FOCUS_CULTIVATE:
		return
	if focus != FOCUS_TRAVEL:
		if not ok:
			var label: String = _base_focus_label()
			choose_cultivate()
			fallback_note = _t(
				"ui.turn.fallback_could_not_do",
				{"focus": label},
				"{focus}: could not be done. Focus back to Cultivate."
			)
		return
	var arrived: bool = here_id == destination_id
	if arrived or not ok:
		var old: String = destination_name
		choose_cultivate()
		if arrived:
			fallback_note = _t(
				"ui.turn.fallback_travel_arrived",
				{"place": old},
				"Travel to {place}: you arrived. Focus back to Cultivate."
			)
		else:
			fallback_note = _t(
				"ui.turn.fallback_travel_failed",
				{"place": old},
				"Travel to {place}: the journey could not start. Focus back to Cultivate."
			)


static var _token_re: RegEx = null


func _t(key: String, params: Dictionary = {}, fallback_tpl: String = "") -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key) or fallback_tpl == "":
			return l.t(key, params)
		return l.substitute_tokens(fallback_tpl, params)
	var tpl: String = fallback_tpl if fallback_tpl != "" else key
	if params.is_empty() or not tpl.contains("{"):
		return tpl
	if _token_re == null:
		_token_re = RegEx.new()
		_token_re.compile("\\{([A-Za-z0-9_]+)\\}")
	var matches: Array[RegExMatch] = _token_re.search_all(tpl)
	if matches.is_empty():
		return tpl
	var parts := PackedStringArray()
	var cursor: int = 0
	for m in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		if start_idx > cursor:
			parts.append(tpl.substr(cursor, start_idx - cursor))
		var tok_name: String = m.get_string(1)
		parts.append(str(params[tok_name]) if params.has(tok_name) else m.get_string(0))
		cursor = end_idx
	if cursor < tpl.length():
		parts.append(tpl.substr(cursor))
	return "".join(parts)


# --- Observer Clock (`ADR-0017` §3, Story 1.3) -------------------------------------------------------


func _now_msec() -> int:
	if observer_clock_msec.is_valid():
		return int(observer_clock_msec.call())
	return Time.get_ticks_msec()


## Configures Observer Clock intervals, autosave thresholds, Run-Until cap, and Fast-Forward Recap
## knobs from `assets/data/observer_mode.json` (accepting either the full config or its `"clock"` block).
func configure_observer(observer_cfg: Dictionary) -> void:
	if observer_cfg.is_empty():
		return
	var clk: Dictionary = (
		observer_cfg["clock"] as Dictionary
		if observer_cfg.get("clock", null) is Dictionary
		else observer_cfg
	)
	var raw_base: Variant = clk.get("base_interval_ms", null)
	if raw_base is Dictionary:
		var bi: Dictionary = raw_base as Dictionary
		for sp in OBSERVER_RUN_SPEEDS:
			if bi.has(sp):
				observer_base_interval_ms[sp] = maxi(0, int(bi[sp]))
	if clk.has("min_ui_frame_gap_ms"):
		observer_min_ui_frame_gap_ms = maxi(1, int(clk["min_ui_frame_gap_ms"]))
	if clk.has("autosave_interval_sec"):
		observer_autosave_interval_sec = maxf(1.0, float(clk["autosave_interval_sec"]))
	if clk.has("manual_pause_autosave_seasons"):
		observer_manual_pause_autosave_seasons = maxi(1, int(clk["manual_pause_autosave_seasons"]))
	if clk.has("run_until_max_seasons"):
		observer_run_until_max_seasons = maxi(1, int(clk["run_until_max_seasons"]))
	if clk.has("recap_min_seasons"):
		observer_recap_min_seasons = maxi(1, int(clk["recap_min_seasons"]))
	if clk.has("recap_top_n"):
		observer_recap_top_n = maxi(1, int(clk["recap_top_n"]))


## Injects a [BackgroundCall] worker for Observer Clock stepping (tests or shared host worker).
func set_observer_job(job: BackgroundCall) -> void:
	_observer_job = job


## Pure Formula A wait timing (`ADR-0017` §3.1, `AC-OG-06`):
## `max(min_ui_frame_gap_ms, base_interval_ms[speed_id] - tick_elapsed_ms)`.
static func formula_a_wait_ms(
	speed_id: String,
	tick_elapsed_ms: int,
	base_intervals: Dictionary = {"1x": 1200, "4x": 300, "10x": 0},
	min_gap_ms: int = 16
) -> int:
	var base_ms: int = maxi(0, int(base_intervals.get(speed_id, 1200)))
	var gap_ms: int = maxi(1, min_gap_ms)
	return maxi(gap_ms, base_ms - maxi(0, tick_elapsed_ms))


## Computes Formula A inter-tick wait in milliseconds using this controller's configured clock knobs.
func compute_observer_wait_ms(speed_id: String, tick_elapsed_ms: int) -> int:
	return formula_a_wait_ms(speed_id, tick_elapsed_ms, observer_base_interval_ms, observer_min_ui_frame_gap_ms)


## True while an off-thread Observer `BackgroundCall` job is in flight.
func is_observer_job_running() -> bool:
	return _observer_job != null and _observer_job.is_running()


## Single-source concurrency guard for Observer/God-Mode mutating controls (`ADR-0006` / `ADR-0017`):
## returns false while any season or background job is in flight so mutating clicks are refused, never queued.
func can_accept_observer_mutation() -> bool:
	return not resolving and not is_observer_job_running() and not multi_run_active and not fight_running


## Returns a deep copy of the last completed `ObserverFrameSnapshot` returned by `observer_step()`.
func last_observer_snapshot() -> Dictionary:
	return _observer_last_snapshot.duplicate(true)


## Returns the elapsed milliseconds of the last completed Observer step and its computed Formula A wait.
func observer_timing_stats() -> Dictionary:
	return {
		"last_tick_elapsed_ms": _observer_last_tick_elapsed_ms,
		"last_wait_ms": _observer_last_wait_ms,
		"wait_left_ms": _observer_wait_left_ms,
	}


## Synchronously latches Pause (`<= 16 ms`), cancels any pending inter-tick wait timer, and never
## queues mutating actions while an in-flight `BackgroundCall` finishes (`ADR-0017` §3.2).
func pause_observer(is_manual: bool = true) -> void:
	var prev_speed: String = observer_speed
	observer_speed = OBSERVER_SPEED_PAUSE
	observer_running = false
	_observer_step_pending = false
	_observer_wait_left_ms = 0.0
	if is_manual:
		observer_run_until = {}
	if prev_speed != OBSERVER_SPEED_PAUSE:
		observer_speed_changed.emit(OBSERVER_SPEED_PAUSE)
	if is_observer_job_running():
		if is_manual and observer_seasons_since_autosave >= observer_manual_pause_autosave_seasons:
			_pending_manual_pause_autosave = true
		return
	_flush_observer_recap_if_due()
	if is_manual and observer_seasons_since_autosave >= observer_manual_pause_autosave_seasons:
		_trigger_observer_autosave("manual_pause")


## Sets the desired Observer Clock speed (`"pause" | "step" | "1x" | "4x" | "10x"`).
## Returns the resulting active speed. Refuses `"step"` without queueing if a job is already resolving.
func set_observer_speed(speed_id: String, is_manual: bool = true) -> String:
	var norm: String = speed_id.strip_edges().to_lower()
	if not (norm in OBSERVER_ALL_SPEEDS):
		norm = OBSERVER_SPEED_PAUSE
	if norm == OBSERVER_SPEED_PAUSE:
		pause_observer(is_manual)
		return observer_speed
	if norm == OBSERVER_SPEED_STEP:
		if resolving or is_observer_job_running() or fight_running or menu_open or multi_run_active:
			return observer_speed
		var prev_s: String = observer_speed
		observer_speed = OBSERVER_SPEED_STEP
		observer_running = true
		_observer_step_pending = true
		_observer_wait_left_ms = 0.0
		_pending_manual_pause_autosave = false
		if observer_last_autosave_msec <= 0:
			observer_last_autosave_msec = _now_msec()
		if prev_s != observer_speed:
			observer_speed_changed.emit(observer_speed)
		return observer_speed
	# Continuous run speed: "1x", "4x", or "10x".
	var prev_run: String = observer_speed
	observer_last_run_speed = norm
	observer_speed = norm
	observer_running = true
	_observer_step_pending = false
	_pending_manual_pause_autosave = false
	if not is_observer_job_running():
		_observer_wait_left_ms = 0.0
	if observer_last_autosave_msec <= 0:
		observer_last_autosave_msec = _now_msec()
	if prev_run != observer_speed:
		observer_speed_changed.emit(observer_speed)
	return observer_speed


## Resumes continuous Observer playback at [member observer_last_run_speed] (`"1x" | "4x" | "10x"`).
func resume_observer() -> String:
	var target_speed: String = (
		observer_last_run_speed if (observer_last_run_speed in OBSERVER_RUN_SPEEDS) else OBSERVER_SPEED_1X
	)
	return set_observer_speed(target_speed, true)


## Toggles between Pause and [member observer_last_run_speed] (`Space` hotkey binding).
func toggle_observer_pause() -> String:
	if observer_running or observer_speed != OBSERVER_SPEED_PAUSE:
		pause_observer(true)
		return observer_speed
	return resume_observer()


## Arms a `"Run Until..."` stop predicate (`ADR-0017` §3.4) with the configured `run_until_max_seasons`
## safety cap and starts playback at [param speed_id] (`"1x" | "4x" | "10x"`, default `"10x"`).
## Passing an empty predicate or one with an empty `"kind"` clears any armed Run-Until target cleanly.
func arm_run_until(predicate: Dictionary, speed_id: String = OBSERVER_SPEED_10X) -> bool:
	if predicate.is_empty() or str(predicate.get("kind", "")).strip_edges() == "":
		clear_run_until()
		return false
	var armed: Dictionary = predicate.duplicate(true)
	var cap: int = clampi(
		int(armed.get("max_seasons", observer_run_until_max_seasons)), 1, observer_run_until_max_seasons
	)
	armed["max_seasons"] = cap
	armed["seasons_elapsed"] = 0
	observer_run_until = armed
	var target_sp: String = speed_id if (speed_id in OBSERVER_RUN_SPEEDS) else OBSERVER_SPEED_10X
	set_observer_speed(target_sp, true)
	return true


## Clears any armed `"Run Until..."` stop predicate without changing the current speed.
func clear_run_until() -> void:
	observer_run_until = {}


## Resets wall-time and season counters after an Observer autosave completes cleanly.
func mark_observer_autosave_completed() -> void:
	observer_seasons_since_autosave = 0
	observer_last_autosave_msec = _now_msec()
	_pending_manual_pause_autosave = false


## Builds the ranked top-N Fast-Forward Recap digest accumulated over the current `>= 4x` span.
func build_observer_recap() -> Dictionary:
	var ranked: Array = _recap_entries.duplicate(true)
	ranked.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			var ad: Dictionary = a as Dictionary if a is Dictionary else {}
			var bd: Dictionary = b as Dictionary if b is Dictionary else {}
			var sa: float = float(ad.get("score", ad.get("importance", 0.0)))
			var sb: float = float(bd.get("score", bd.get("importance", 0.0)))
			if sa != sb:
				return sa > sb
			var pa: int = int(ad.get("priority", 999))
			var pb: int = int(bd.get("priority", 999))
			if pa != pb:
				return pa < pb
			return int(ad.get("_seq", 0)) < int(bd.get("_seq", 0))
	)
	var limit: int = mini(ranked.size(), observer_recap_top_n)
	var top_items: Array = []
	for i in limit:
		var item: Variant = ranked[i]
		if item is Dictionary:
			var clean: Dictionary = (item as Dictionary).duplicate(true)
			clean.erase("_seq")
			top_items.append(clean)
		else:
			top_items.append(item)
	return {
		"from_season": _recap_from_season,
		"to_season": _recap_to_season,
		"seasons_elapsed": _recap_seasons_count,
		"total_events": _recap_entries.size(),
		"items": top_items,
	}


## Clears the accumulated Fast-Forward Recap buffer.
func reset_observer_recap() -> void:
	_recap_active = false
	_recap_from_season = -1
	_recap_to_season = -1
	_recap_seasons_count = 0
	_recap_entries.clear()


## Advances the Observer Clock loop by [param delta] seconds on the main thread (`ADR-0006` D6,
## `ADR-0017` §3). Collects finished `BackgroundCall` results, enforces Formula A inter-tick waits,
## defers dispatch while a `GameQuery` or modal inhibitor is active, and dispatches at most one
## `observer_step()` worker job at a time.
func poll_observer(delta: float) -> Dictionary:
	# 1. Collect finished worker job first.
	if _observer_job != null and _observer_job.is_done():
		var raw_res: Variant = _observer_job.finish()
		resolving = false
		var elapsed_ms: int = maxi(0, _now_msec() - _observer_tick_started_msec)
		_observer_last_tick_elapsed_ms = elapsed_ms
		var res_dict: Dictionary = raw_res as Dictionary if raw_res is Dictionary else {}
		_on_observer_step_finished(res_dict, elapsed_ms)
		return {
			"dispatched": false,
			"completed": true,
			"running": observer_running,
			"result": res_dict,
			"snapshot": _observer_last_snapshot,
		}

	# 2. Never overlap jobs while a worker is still executing.
	if is_observer_job_running() or resolving:
		return {"dispatched": false, "completed": false, "running": true}

	# 3. Idle while paused.
	if not observer_running or observer_speed == OBSERVER_SPEED_PAUSE:
		return {"dispatched": false, "completed": false, "running": false}

	# 4. Defer next tick cleanly if a read-only GameQuery or modal inhibitor is active.
	if observer_query_pending or menu_open or fight_running or full_screen_open or multi_run_active:
		return {"dispatched": false, "completed": false, "running": true, "deferred": true}

	# 5. Count down Formula A wait timer.
	if _observer_wait_left_ms > 0.0:
		_observer_wait_left_ms = maxf(0.0, _observer_wait_left_ms - maxf(0.0, delta) * 1000.0)
		if _observer_wait_left_ms > 0.0:
			return {
				"dispatched": false,
				"completed": false,
				"running": true,
				"waiting_ms": _observer_wait_left_ms,
			}

	# 6. Dispatch one off-thread observer_step() job via BackgroundCall.
	if _observer_job == null:
		_observer_job = BackgroundCall.new()
	var speed_arg: String = observer_speed
	var prefs_arg: Dictionary = observer_auto_pause_prefs.duplicate(true)
	var run_until_arg: Dictionary = observer_run_until.duplicate(true)
	_observer_tick_started_msec = _now_msec()
	_observer_last_dispatch_speed = speed_arg
	resolving = true
	var started: bool = _observer_job.start(_call_observer_step.bind(speed_arg, prefs_arg, run_until_arg))
	if not started:
		resolving = false
		pause_observer(false)
		return {"dispatched": false, "completed": false, "running": false, "error": "thread_start_failed"}
	return {"dispatched": true, "completed": false, "running": true}


## Stops Observer dispatch immediately without blocking on an in-flight thread.
func stop_observer() -> void:
	var prev_speed: String = observer_speed
	observer_speed = OBSERVER_SPEED_PAUSE
	observer_running = false
	_observer_step_pending = false
	_observer_wait_left_ms = 0.0
	observer_run_until = {}
	_pending_manual_pause_autosave = false
	if prev_speed != OBSERVER_SPEED_PAUSE:
		observer_speed_changed.emit(OBSERVER_SPEED_PAUSE)


## Clean teardown before close/load (`ADR-0017` §3.2): stops dispatch, joins any active Observer
## `BackgroundCall` thread, clears [member resolving], and cancels any in-flight rating worker batch.
func cancel_and_join() -> Variant:
	stop_observer()
	var last_res: Variant = null
	if _observer_job != null and _observer_job.is_running():
		last_res = _observer_job.finish()
	resolving = false
	var target: Object = _session
	if target != null and target.has_method(&"cancel_ratings"):
		target.call(&"cancel_ratings")
	return last_res


func _call_observer_step(speed_id: String, prefs: Dictionary, run_until: Dictionary) -> Dictionary:
	var target: Object = _session
	if target == null or not target.has_method(&"observer_step"):
		return {"ok": false, "reason": "observer_step_unavailable", "lines": [], "events": []}
	var step_fn: Callable = Callable(target, &"observer_step").bind(speed_id, prefs, run_until)
	if target.has_method(&"run"):
		var wrapped: Variant = target.call(&"run", step_fn)
		return wrapped as Dictionary if wrapped is Dictionary else {"ok": false, "lines": [], "events": []}
	var direct: Variant = step_fn.call()
	return direct as Dictionary if direct is Dictionary else {"ok": false, "lines": [], "events": []}


func _on_observer_step_finished(res: Dictionary, tick_elapsed_ms: int) -> void:
	var snap: Dictionary = {}
	if res.get("snapshot", null) is Dictionary:
		snap = (res["snapshot"] as Dictionary).duplicate(true)
	elif res.get("observer_snapshot", null) is Dictionary:
		snap = (res["observer_snapshot"] as Dictionary).duplicate(true)
	else:
		snap = res.duplicate(true)
	_observer_last_snapshot = snap

	var ok: bool = bool(res.get("ok", false))
	var cur_season_idx: int = int(
		snap.get("season_index", res.get("season_index", snap.get("abs_season", -1)))
	)
	if ok:
		observer_seasons_since_autosave += 1
		if _observer_last_dispatch_speed in [OBSERVER_SPEED_4X, OBSERVER_SPEED_10X]:
			_accumulate_recap_delta(snap, res, cur_season_idx)
		if not observer_run_until.is_empty():
			observer_run_until["seasons_elapsed"] = int(observer_run_until.get("seasons_elapsed", 0)) + 1

	observer_frame_ready.emit(_observer_last_snapshot)

	var active_run_until: Dictionary = observer_run_until.duplicate(true)
	var banner: Dictionary = _extract_pause_banner(snap, res)
	if banner.is_empty() and ok and not observer_run_until.is_empty():
		var elapsed_ru: int = int(observer_run_until.get("seasons_elapsed", 0))
		var cap_ru: int = int(observer_run_until.get("max_seasons", observer_run_until_max_seasons))
		if elapsed_ru >= cap_ru:
			banner = {
				"kind": "observer_auto_pause",
				"trigger_key": "run_until_target_reached",
				"reason": "run_until_cap_reached",
				"run_until_reason_key": "ui.observer.run_until_stopped_cap",
				"run_until_reason_params": {"seasons": elapsed_ru, "cap": cap_ru},
				"reason_key": "ui.observer.run_until_stopped_cap",
				"reason_params": {"seasons": elapsed_ru, "cap": cap_ru},
				"seasons_elapsed": elapsed_ru,
				"rows": [],
				"overflow_count": 0,
				"overflow_ids": [],
			}

	if not banner.is_empty():
		_attach_banner_date_and_run_until_reason(banner, snap, res, active_run_until, cur_season_idx)
		var was_speed: String = observer_speed
		observer_speed = OBSERVER_SPEED_PAUSE
		observer_running = false
		_observer_step_pending = false
		_observer_wait_left_ms = 0.0
		observer_run_until = {}
		if was_speed != OBSERVER_SPEED_PAUSE:
			observer_speed_changed.emit(OBSERVER_SPEED_PAUSE)
		var recap_dict: Dictionary = _flush_observer_recap_if_due()
		if not recap_dict.is_empty():
			banner["recap"] = recap_dict.duplicate(true)
		observer_auto_paused.emit(banner)
	elif _observer_step_pending:
		_observer_step_pending = false
		var prev_st: String = observer_speed
		observer_speed = OBSERVER_SPEED_PAUSE
		observer_running = false
		_observer_wait_left_ms = 0.0
		if prev_st != OBSERVER_SPEED_PAUSE:
			observer_speed_changed.emit(OBSERVER_SPEED_PAUSE)
	elif not ok:
		pause_observer(false)
	elif observer_running and observer_speed in OBSERVER_RUN_SPEEDS:
		var wait_ms: int = compute_observer_wait_ms(observer_speed, tick_elapsed_ms)
		_observer_last_wait_ms = wait_ms
		_observer_wait_left_ms = float(wait_ms)
	else:
		# Paused mid-flight by the user: do not re-arm timer; flush recap if ready.
		_observer_wait_left_ms = 0.0
		_flush_observer_recap_if_due()

	# Wall-time or deferred manual-pause autosave checks (strictly after job completion).
	if _pending_manual_pause_autosave:
		_pending_manual_pause_autosave = false
		if observer_seasons_since_autosave >= observer_manual_pause_autosave_seasons:
			_trigger_observer_autosave("manual_pause")
	elif ok and observer_seasons_since_autosave > 0:
		if observer_last_autosave_msec <= 0:
			observer_last_autosave_msec = _now_msec()
		elif _now_msec() - observer_last_autosave_msec >= int(observer_autosave_interval_sec * 1000.0):
			_trigger_observer_autosave("wall_time")


func _extract_pause_banner(snap: Dictionary, res: Dictionary) -> Dictionary:
	var raw_pb: Variant = snap.get("pause_banner", res.get("pause_banner", null))
	if raw_pb is Dictionary and not (raw_pb as Dictionary).is_empty():
		var pb: Dictionary = raw_pb as Dictionary
		if bool(pb.get("paused", true)):
			return pb.duplicate(true)
	for ev in Array(res.get("events", [])):
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "observer_auto_pause":
			return (ev as Dictionary).duplicate(true)
	if bool(res.get("auto_paused", false)):
		return {
			"kind": "observer_auto_pause",
			"rows": [],
			"overflow_count": 0,
			"overflow_ids": [],
		}
	return {}


func _accumulate_recap_delta(snap: Dictionary, res: Dictionary, season_idx: int) -> void:
	if not _recap_active:
		_recap_active = true
		_recap_from_season = season_idx
		_recap_seasons_count = 0
		_recap_entries.clear()
	_recap_seasons_count += 1
	if season_idx >= 0:
		_recap_to_season = season_idx
	var raw_delta: Variant = snap.get("recap_delta", res.get("recap_delta", null))
	if raw_delta is Array:
		for item in raw_delta as Array:
			if item is Dictionary:
				var entry: Dictionary = (item as Dictionary).duplicate(true)
				entry["_seq"] = _recap_entries.size()
				_recap_entries.append(entry)
			elif item != null:
				_recap_entries.append({"title": str(item), "_seq": _recap_entries.size()})


func _attach_banner_date_and_run_until_reason(
	banner: Dictionary,
	snap: Dictionary,
	res: Dictionary,
	active_run_until: Dictionary,
	cur_season_idx: int
) -> void:
	var date_d: Dictionary = Dictionary(snap.get("date", {})) if snap.get("date", null) is Dictionary else {}
	if not banner.has("year"):
		var y_val: int = int(date_d.get("year", snap.get("year", res.get("year", 0))))
		if y_val <= 0 and cur_season_idx >= 0:
			y_val = int(cur_season_idx / 4)
		if y_val > 0:
			banner["year"] = y_val
	if not banner.has("season"):
		if date_d.has("season"):
			banner["season"] = posmod(int(date_d.get("season", 0)), 4)
		elif snap.has("season"):
			banner["season"] = posmod(int(snap.get("season", 0)), 4)
		elif res.has("season"):
			banner["season"] = posmod(int(res.get("season", 0)), 4)
		elif cur_season_idx >= 0:
			banner["season"] = posmod(cur_season_idx, 4)
	if not banner.has("abs_season") and cur_season_idx >= 0:
		banner["abs_season"] = cur_season_idx

	if str(banner.get("run_until_reason_key", "")).strip_edges() != "":
		return
	var cap_hit: bool = bool(
		res.get("run_until_cap_reached", snap.get("run_until_cap_reached", false))
	) or str(banner.get("reason", "")) == "run_until_cap_reached"
	var ru_hit: bool = cap_hit or bool(
		res.get("run_until_reached", snap.get("run_until_reached", false))
	) or str(banner.get("trigger_key", "")) == "run_until_target_reached"
	var ru_row_kind: String = ""
	if not ru_hit:
		for raw_r in Array(banner.get("rows", [])):
			if raw_r is Dictionary and str((raw_r as Dictionary).get("trigger_key", "")) == "run_until_target_reached":
				ru_hit = true
				if bool((raw_r as Dictionary).get("cap_reached", false)):
					cap_hit = true
				ru_row_kind = str((raw_r as Dictionary).get("run_until_kind", ""))
				break
	if not ru_hit:
		return
	var reason_key: String = ""
	var reason_params: Dictionary = {}
	if cap_hit:
		var cap_n: int = int(active_run_until.get("max_seasons", observer_run_until_max_seasons))
		var el_n: int = int(banner.get("seasons_elapsed", active_run_until.get("seasons_elapsed", cap_n)))
		reason_key = "ui.observer.run_until_stopped_cap"
		reason_params = {"seasons": el_n, "cap": cap_n}
	else:
		var pred_kind: String = str(active_run_until.get("kind", ru_row_kind)).strip_edges().to_lower()
		match pred_kind:
			"year_n":
				reason_key = "ui.observer.run_until_stopped_year"
				reason_params = {
					"year": int(active_run_until.get("target_year", banner.get("year", 0)))
				}
			"next_watched_event":
				reason_key = "ui.observer.run_until_stopped_watched"
			"next_arc_climax":
				reason_key = "ui.observer.run_until_stopped_arc"
			"npc_breakthrough_or_death":
				var pid_s: String = str(active_run_until.get("person_id", ""))
				var nm_s: String = str(active_run_until.get("person_name", pid_s))
				reason_key = "ui.observer.run_until_stopped_npc"
				reason_params = {"person_id": pid_s, "name": nm_s}
			"next_era":
				reason_key = "ui.observer.run_until_stopped_era"
			_:
				reason_key = "ui.observer.run_until_stopped_target"
				if pred_kind != "":
					reason_params = {"kind": pred_kind}
	banner["run_until_reason_key"] = reason_key
	banner["run_until_reason_params"] = reason_params
	banner["reason_key"] = reason_key
	banner["reason_params"] = reason_params


func _flush_observer_recap_if_due() -> Dictionary:
	if not _recap_active:
		return {}
	var should_emit: bool = _recap_seasons_count >= observer_recap_min_seasons
	var digest: Dictionary = build_observer_recap() if should_emit else {}
	reset_observer_recap()
	if should_emit:
		observer_recap_ready.emit(digest)
		return digest
	return {}


func _trigger_observer_autosave(reason: String) -> void:
	observer_seasons_since_autosave = 0
	observer_last_autosave_msec = _now_msec()
	_pending_manual_pause_autosave = false
	observer_autosave_due.emit(reason)
