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
