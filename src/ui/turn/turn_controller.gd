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

var _session: Object
## The chosen focus (FOCUS_*).
var focus: String = FOCUS_CULTIVATE
## Travel's destination place id ("" for other focuses).
var destination_id: String = ""
## Travel's destination name, for labels.
var destination_name: String = ""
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


func _init(session: Object, loc_service: Loc = null) -> void:
	_session = session
	loc = loc_service


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


## Arms the post-inhibitor End-turn cooldown (hud.md:547, default 0.5 s).
func arm_cooldown(seconds: float = 0.5) -> void:
	end_turn_cooldown_left = maxf(0.0, seconds)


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
	return tr_text("%d%% yield") % focus_yield_pct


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


## Tooltip payload for the Z5 non-blocking reminder pip (hud.md element 15).
func reminder_tooltip() -> Dictionary:
	if reminder_alerts.is_empty():
		return {}
	var lines: Array = []
	for raw_r in reminder_alerts:
		if raw_r is Dictionary:
			lines.append("• " + str((raw_r as Dictionary).get("text", (raw_r as Dictionary).get("action", ""))))
		else:
			lines.append("• " + str(raw_r))
	return {
		"id": "z5_reminder_pip",
		"title": tr_text("Reminders (%d)") % lines.size(),
		"fact": tr_text("Non-blocking · does not stop End turn"),
		"summary": tr_text("Optional opportunities or tasks waiting this season:"),
		"lines": lines,
	}


## Pure read-only check whether [param focus_kind] can legally run this season (zero session mutation).
## Returns `{ok: bool, reason: String}`. Refuses `"draw_talisman"` whenever remaining season focus
## yield is below 50% (`time-and-turn.md` Rule 9 Group 3) or `pending_blocker().kind != "none"`.
func can_do(focus_kind: String) -> Dictionary:
	if resolving:
		return {"ok": false, "code": "resolving", "reason": tr_text("The season is resolving.")}
	if multi_run_active:
		return {"ok": false, "code": "multi_run_active", "reason": tr_text("A multi-season action is running.")}
	if _session_is_life_over():
		return {"ok": false, "code": "life_over", "reason": tr_text("This life has ended.")}
	var blk: Dictionary = _session_pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind != "" and bkind != "none":
		var breason: String = str(blk.get("reason", ""))
		if breason == "":
			breason = tr_text("Locked while a blocking decision is waiting.")
		return {"ok": false, "code": "look_only_lock", "reason": breason}
	if focus_kind == FOCUS_DRAW_TALISMAN:
		var eff_pct: int = _effective_focus_yield_pct()
		if eff_pct < 50:
			return {
				"ok": false,
				"code": "focus_low",
				"reason": tr_text("Requires at least 50%% of the season remaining (currently %d%%)") % eff_pct,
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
	if resolving:
		return tr_text("The world turns…")
	if multi_run_active:
		return tr_text("The world turns…")
	if _session_is_life_over():
		return tr_text("Life ended")
	var blk: Dictionary = _session_pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind == "life_over":
		return tr_text("Life ended")
	if bkind == "perk_pick":
		return tr_text("Choose Destiny Perk")
	if bkind == "event":
		return tr_text("Event waiting")
	if bkind == "mercy":
		return tr_text("Mercy waiting")
	if check_focus_reason != "":
		return tr_text("Check focus") + ": " + check_focus_reason
	if checking_preview:
		return tr_text("Checking focus…")
	return tr_text("End turn") + ": " + focus_label()


## The focus as the selector shows it, including remaining yield when timed interactions taxed the season.
func focus_label() -> String:
	var base: String = _base_focus_label()
	if focus_yield_pct < 100:
		return "%s (%s)" % [base, focus_yield_note()]
	return base


func _base_focus_label() -> String:
	match focus:
		FOCUS_TRAVEL:
			return tr_text("Travel to") + " " + destination_name
		FOCUS_EXPLORE:
			return tr_text("Explore")
		FOCUS_MISSION:
			return tr_text("Mission")
		FOCUS_DRAW_TALISMAN:
			var nm: String = draw_talisman_label if draw_talisman_label != "" else str(draw_talisman_params.get("template_id", "Talisman"))
			return tr_text("Draw") + " " + nm
		FOCUS_CLOSED_DOOR:
			return tr_text("Closed door (%dy)") % closed_door_years
		FOCUS_RETREAT_UNTIL_RIPE:
			return tr_text("Retreat until ripe") + ((" (%s)" % retreat_recipe_label) if retreat_recipe_label != "" else "")
	return tr_text("Cultivate")


## The End turn gate (hud.md:544-549 & ADR-0006 Decision 6): returns {ok, blocker, reason}.
## Enforces every inhibitor in order and never reads the session while [member resolving] is true
## or accesses mutable session properties directly.
func gate() -> Dictionary:
	if resolving:
		return {"ok": false, "blocker": "resolving", "reason": tr_text("The season is resolving.")}
	if multi_run_active:
		return {"ok": false, "blocker": "multi_run", "reason": tr_text("A multi-season action is running.")}
	if fight_running:
		return {"ok": false, "blocker": "fight", "reason": tr_text("A fight or tribulation is in progress.")}
	if post_turn_pending:
		return {"ok": false, "blocker": "post_turn", "reason": tr_text("Finish reviewing the turn summary first.")}
	if end_turn_cooldown_left > 0.0:
		return {"ok": false, "blocker": "cooldown", "reason": tr_text("Too soon after the last turn.")}
	if full_screen_open:
		return {"ok": false, "blocker": "full_screen", "reason": tr_text("Close the open screen first.")}
	if menu_open:
		return {"ok": false, "blocker": "menu", "reason": tr_text("Close the game menu first.")}
	if window_open:
		return {"ok": false, "blocker": "window_open", "reason": tr_text("Close the open window first.")}
	if _session_is_life_over():
		return {"ok": false, "blocker": "life_over", "reason": tr_text("This life has ended.")}
	var blk: Dictionary = _session_pending_blocker()
	var bkind: String = str(blk.get("kind", "none"))
	if bkind != "" and bkind != "none":
		var breason: String = str(blk.get("reason", ""))
		if breason == "":
			match bkind:
				"life_over":
					breason = tr_text("This life has ended.")
				"perk_pick":
					breason = tr_text("Choose a Destiny Perk first.")
				"mercy":
					breason = tr_text("A mercy decision is waiting for your answer.")
				_:
					breason = tr_text("An event is waiting for your answer.")
		return {"ok": false, "blocker": bkind, "reason": breason}
	if check_focus_reason != "":
		return {"ok": false, "blocker": "check_focus", "reason": tr_text("Check focus") + ": " + check_focus_reason}
	if checking_preview:
		return {"ok": false, "blocker": "checking_preview", "reason": tr_text("Checking focus…")}
	if focus == FOCUS_TRAVEL and destination_id == "":
		return {"ok": false, "blocker": "can_do", "reason": tr_text("Pick a destination on the map.")}
	if focus == FOCUS_DRAW_TALISMAN:
		var dt_chk: Dictionary = can_do(FOCUS_DRAW_TALISMAN)
		if not bool(dt_chk.ok):
			return {"ok": false, "blocker": "can_do", "reason": str(dt_chk.reason)}
		if str(draw_talisman_params.get("template_id", draw_talisman_params.get("talisman_id", ""))) == "":
			return {"ok": false, "blocker": "can_do", "reason": tr_text("Pick a talisman design first.")}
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
		return {"kind": "event", "title": "", "reason": tr_text("An event is waiting for your answer.")}
	if target.has_method(&"has_pending_mercy") and bool(target.call(&"has_pending_mercy")):
		return {"kind": "mercy", "title": "", "reason": tr_text("A mercy decision is waiting for your answer.")}
	return {"kind": "none", "title": "", "reason": ""}


## Runs the season for the chosen focus through the session's existing command, by GameSession.run so the result
## carries its events (ADR-0006 decision 7). Call it only when [method gate] is ok (on the worker thread from the
## screen). Returns the session's {ok, lines, events}.
func end_turn() -> Dictionary:
	match focus:
		FOCUS_TRAVEL:
			return _session.run(_session.travel.bind(destination_id))
		FOCUS_EXPLORE:
			return _session.run(_session.explore)
		FOCUS_MISSION:
			return _session.run(_session.mission)
		FOCUS_DRAW_TALISMAN:
			return _session.run(_session.draw_talisman.bind(draw_talisman_params.duplicate(true)))
	return _session.run(_session.cultivate.bind(1))


## Applies the default-focus rule after a turn (The turn: Default focus): the focus carries over; a journey that has
## arrived (or could not start), and any other focus that could not be done, falls back to Cultivate, and
## [member fallback_note] names the old focus and why. Resets [member focus_yield_pct] to 100 ONLY when
## [code]result.ok == true[/code] (ADR-0006 Decision 6).
## [param here_id] is the player's place after the turn (the screen reads it with GameQuery: the controller reads no
## session state of its own, ADR-0006 decision 4).
func after_turn(result: Dictionary, here_id: String) -> void:
	fallback_note = ""   # a note is shown for the turn that made it, not carried into the next one
	var ok: bool = bool(result.get("ok", false))
	if ok:
		focus_yield_pct = 100
	if focus == FOCUS_CULTIVATE:
		return
	if focus != FOCUS_TRAVEL:
		if not ok:
			var label: String = _base_focus_label()
			choose_cultivate()
			fallback_note = label + ": " + tr_text("could not be done") + ". " + tr_text("Focus back to Cultivate.")
		return
	var arrived: bool = here_id == destination_id
	if arrived or not ok:
		var why: String = tr_text("you arrived") if arrived else tr_text("the journey could not start")
		var old: String = destination_name
		choose_cultivate()
		fallback_note = tr_text("Travel to") + " " + old + ": " + why + ". " + tr_text("Focus back to Cultivate.")


## Translates [param text] via the injected [Loc] service (resolving semantic dot-keys or known UI phrases).
func tr_text(text: String) -> String:
	var l: Loc = _loc()
	if l.has_key(text):
		return l.t(text)
	return HudReadouts.t_dyn(text, l)
