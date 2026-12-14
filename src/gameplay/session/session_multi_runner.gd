extends RefCounted
## Stepped multi-season commands (`closed_door`, `seal_phu_bao`, `retreat_until_ripe`), boundary safety stops,
## and seclusion digest compiler (time-and-turn.md Rules 7-8, ADR-0006).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession] or [Advisor].

const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _POST_SECLUSION_EMERGENCE_MIN_SEASONS := 12
const _HEART_DEMON_WAKE_THRESHOLD := 40.0

## Single source of truth for opt-in / default-ON retreat wake preferences (Opus P3-1, Council P0-6).
const DEFAULT_RETREAT_WAKE_PREFS := {
	"quest_deadline": true,
	"watched_auction": true,
	"upkeep_shortfall": true,
	"heart_demon": true,
	"open_secret_realm": false,
	"ripe_herb": false,
}


## Reads `closed_door.post_seclusion_emergence_min_seasons` from `session_actions.json` (default 12).
static func post_seclusion_emergence_min_seasons(gd: GameData) -> int:
	if gd != null:
		var cd: Dictionary = Dictionary(gd.session().get("closed_door", {}))
		if cd.has("post_seclusion_emergence_min_seasons"):
			return maxi(1, int(cd["post_seclusion_emergence_min_seasons"]))
	return _POST_SECLUSION_EMERGENCE_MIN_SEASONS


## Reads `closed_door.heart_demon_wake_threshold` from `session_actions.json` (default 40.0).
static func heart_demon_wake_threshold(gd: GameData) -> float:
	if gd != null:
		var cd: Dictionary = Dictionary(gd.session().get("closed_door", {}))
		if cd.has("heart_demon_wake_threshold"):
			return maxf(1.0, float(cd["heart_demon_wake_threshold"]))
	return _HEART_DEMON_WAKE_THRESHOLD


## Shared retreat entry validator for BOTH synchronous `closed_door(years)` and stepped
## `multi_begin("closed_door" | "retreat_until_ripe")` (Codex #06).
## Enforces active session, guard, no active multi-season job, safe seclusion location,
## >= 50% season focus, and non-bottleneck (unless `opts.allow_at_bottleneck == true` for herb retreats).
static func validate_retreat_entry(s: Object, opts: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null or s.player == null or s.gd == null:
		return _multi_fail("no_game", "no_game", ["No game in progress."])
	var is_preview: bool = bool(opts.get("is_preview", false))
	if not is_preview:
		var g: Dictionary = s._guard(true)
		if not bool(g.ok):
			var gr: String = s._guard_reason(g)
			return _multi_fail(gr, gr, Array(g.get("lines", ["Cannot enter closed-door seclusion now."])))
		if not s._multi_run.is_empty() or s.player.sealing_job != null:
			return _multi_fail(
				"multi_already_active",
				"a multi-season job is already active",
				["A multi-season job is already in progress."]
			)
	if not s.is_safe_seclusion_location():
		return _multi_fail(
			"unsafe_location",
			"unsafe_location",
			["You cannot enter closed-door seclusion here; return to your home, a settled town/city, or your sect seat."]
		)
	var f_yield: float = InteractionRules.focus_yield_share(s.season_time_used)
	if f_yield < 0.50 - 1e-9:
		return _multi_fail(
			"insufficient_focus_time",
			"insufficient_focus_time",
			["Insufficient focus time left this season (%.0f%%; requires at least 50%%)." % (f_yield * 100.0)]
		)
	var allow_bn: bool = bool(opts.get("allow_at_bottleneck", false))
	if not allow_bn and CultivationRules.at_bottleneck(s.player, s.gd):
		return _multi_fail(
			"bottleneck",
			"bottleneck",
			["Already at a bình cảnh (bottleneck); break through before entering closed-door seclusion."],
			{
				"bottleneck": true,
				"stop_reason": "bottleneck",
				"seasons_done": 0,
				"auto_stopped": true,
				"auto_stops": [],
				"tu_vi": 0.0,
				"retained_tu_vi": 0.0,
				"discarded_tu_vi": 0.0,
			}
		)
	return {"ok": true, "code": "", "reason": "", "lines": []}


static func _multi_fail(code: String, reason: String, lines: Array, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "code": code, "reason": reason, "lines": lines}
	out.merge(extra, true)
	return out


static func _snapshot_open_secret_realms(s: Object) -> Dictionary:
	var out: Dictionary = {}
	if s.db == null:
		return out
	for p in s.db.all("places"):
		if p is Dictionary and (p as Dictionary).has("cycle") and bool((p as Dictionary).get("open", false)):
			var pid: String = str((p as Dictionary).get("id", ""))
			if pid != "":
				out[pid] = true
	for cyc in EvergreenWorldCycles.get_active_cycles(s.db, s.season_index(), EvergreenWorldCycles.CYCLE_SECRET_REALM):
		if cyc is Dictionary:
			var cid: String = str((cyc as Dictionary).get("place_id", (cyc as Dictionary).get("site_id", "")))
			if cid != "":
				out[cid] = true
	return out


static func _snapshot_mature_planted_herbs(s: Object) -> Dictionary:
	var out: Dictionary = {}
	if s.db == null or s.player == null or s.gd == null:
		return out
	for it in s.db.items_of(s.player.id):
		if not (it is Dictionary):
			continue
		var itd: Dictionary = it as Dictionary
		if str(itd.get("kind", "")) != "herb" or int(itd.get("plot", -1)) < 0:
			continue
		var hdef: Dictionary = s.gd.herb(str(itd.get("template", "")))
		var mat_y: float = maxf(0.0, float(hdef.get("mature_years", 1.0)))
		if float(itd.get("age", 0.0)) >= mat_y - 1e-9:
			out[str(itd.get("id", ""))] = true
	return out


static func _init_multi_run(
	s: Object, kind: String, planned: int, elapsed: int, ack_ls: bool, extra: Dictionary = {}
) -> void:
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, s.sheet()).total)
	var ls_warn_now: bool = ls_total <= 0.0 or (ls_total - s.player.age) / ls_total <= _lifespan_warn_share(s) + 1e-9
	var at_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
	s._multi_stop_latched = false
	var run := {
		"kind": kind,
		"planned_seasons": planned,
		"elapsed_seasons": elapsed,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"health_stop_armed": s.player.vitality >= 0.50,
		"lifespan_warn_armed": (not ls_warn_now) or (not ack_ls),
		"started_at_bottleneck": at_bn,
		"was_at_bottleneck": at_bn,
		"wake_quest_fired": {},
		"wake_auction_fired": {},
		"wake_heart_demon_armed": s.player.tam_ma < heart_demon_wake_threshold(s.gd),
		"wake_upkeep_armed": true,
		"wake_secret_realm_fired": _snapshot_open_secret_realms(s),
		"wake_ripe_herb_fired": _snapshot_mature_planted_herbs(s),
		"emergence_fired": false,
		"total_tu_vi": 0.0,
		"retained_tu_vi": 0.0,
		"discarded_tu_vi": 0.0,
		"total_stages": 0,
		"digest_event_ids": [],
		"digest_emitted_ids": {},
		"digest_all_unique_ids": {},
	}
	run.merge(extra, true)
	s._multi_run = run


static func _end_bulk_replan(s: Object, replan: bool = true) -> void:
	var had_bulk: bool = s._bulk_left > 0 or s._bulk_overshoot
	if replan and had_bulk and s._rating_batch != null and not s.life_over and s.ratings_on():
		s._rating_batch.cancel()
		s._rating_batch.finish()
		s._rating_batch = null
		s._bulk_end()
		s._start_ratings()
	else:
		s._bulk_end()


static func _sealing_step_result(
	s: Object,
	ev_start: int,
	done: bool,
	paused: bool,
	stop_reason: String,
	done_reason: String,
	rem_after: int,
	seasons_spent: int,
	lines: Array,
	bchk: Dictionary = {},
	extra: Dictionary = {}
) -> Dictionary:
	var out := {
		"ok": true,
		"code": "",
		"reason": "",
		"done": done,
		"paused": paused,
		"stop_reason": stop_reason,
		"done_reason": done_reason,
		"elapsed_seasons": int(s._multi_run.get("elapsed_seasons", 0)),
		"planned_seasons": int(s._multi_run.get("planned_seasons", rem_after)),
		"seasons_remaining": rem_after,
		"seasons_spent": seasons_spent,
		"sealing_job": Character.normalize_sealing_job(s.player.sealing_job) if not done else null,
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": lines,
	}
	if not bchk.is_empty():
		out["lifespan_warn_triggered"] = bool(bchk.get("lifespan_warn_triggered", false))
		out["lifespan_warn_reset"] = bool(bchk.get("lifespan_warn_reset", false))
		if bchk.get("wake_detail") is Dictionary and not (bchk["wake_detail"] as Dictionary).is_empty():
			out["wake_detail"] = (bchk["wake_detail"] as Dictionary).duplicate(true)
	out.merge(extra, true)
	return out


static func _retreat_step_result(
	s: Object,
	ev_start: int,
	done: bool,
	paused: bool,
	stop_reason: String,
	done_reason: String,
	elapsed: int,
	planned: int,
	start_age: float,
	rid: String,
	seasons_spent: int,
	ripe_herbs: Array,
	digest: Dictionary,
	lines: Array,
	bchk: Dictionary = {},
	include_ls: bool = true
) -> Dictionary:
	var total_tv: float = float(s._multi_run.get("total_tu_vi", 0.0)) if not s._multi_run.is_empty() else float(bchk.get("total_tu_vi", 0.0))
	var retained_tv: float = float(s._multi_run.get("retained_tu_vi", 0.0)) if not s._multi_run.is_empty() else float(bchk.get("retained_tu_vi", 0.0))
	var discarded_tv: float = float(s._multi_run.get("discarded_tu_vi", 0.0)) if not s._multi_run.is_empty() else float(bchk.get("discarded_tu_vi", 0.0))
	var out := {
		"ok": true,
		"code": "",
		"reason": "",
		"done": done,
		"paused": paused,
		"stop_reason": stop_reason,
		"done_reason": done_reason,
		"elapsed_seasons": elapsed,
		"seasons_elapsed": elapsed,
		"years_elapsed": s.player.age - start_age,
		"planned_seasons": planned,
		"seasons_spent": seasons_spent,
		"total_tu_vi": total_tv,
		"retained_tu_vi": retained_tv,
		"discarded_tu_vi": discarded_tv,
		"ripe_recipe_id": rid,
		"ripe_herbs": ripe_herbs,
		"digest": digest,
		"events": s._events.slice(ev_start).duplicate(true) if ev_start >= 0 else [],
		"lines": lines,
	}
	if done:
		var uniq_ev: int = int(
			bchk.get("unique_world_events", Dictionary(s._multi_run.get("digest_all_unique_ids", {})).size())
		)
		var stg_gained: int = int(
			bchk.get("total_stages", int(s._multi_run.get("total_stages", 0)))
		)
		out["completion_summary"] = _build_completion_summary(
			retained_tv, discarded_tv, stg_gained, uniq_ev, elapsed
		)
	if include_ls:
		out["lifespan_warn_triggered"] = bool(bchk.get("lifespan_warn_triggered", false))
		out["lifespan_warn_reset"] = bool(bchk.get("lifespan_warn_reset", false))
	if bchk.get("wake_detail") is Dictionary and not (bchk["wake_detail"] as Dictionary).is_empty():
		out["wake_detail"] = (bchk["wake_detail"] as Dictionary).duplicate(true)
	return out


## Starts a stepped multi-season command (`closed_door`, `seal_phu_bao`, or `retreat_until_ripe`).
## Action. Returns {ok, planned_seasons, preview, lines, events, ...}; a frontend calls it through run() (ADR-0006).
static func multi_begin(s: Object, kind: String, params: Dictionary = {}) -> Dictionary:
	if kind == "closed_door":
		return _multi_begin_closed_door(s, params)
	if kind == "retreat_until_ripe":
		return _multi_begin_retreat_until_ripe(s, params)
	if kind != "seal_phu_bao":
		return _multi_fail(
			"unsupported_kind",
			"unsupported multi-season kind '%s'" % kind,
			["Unsupported multi-season command '%s'." % kind]
		)
	var g: Dictionary = s._guard_talisman_action(true)
	if not bool(g.ok):
		return g
	if not s._multi_run.is_empty() or s.player.sealing_job != null:
		return _multi_fail(
			"multi_already_active",
			"a multi-season job is already active",
			["A multi-season job is already in progress."]
		)
	var tier: int = int(params.get("tier", 2))
	var art_id: String = str(params.get("sealed_art_id", params.get("art_id", "")))
	var opts: Dictionary = {"season_time_used": s.season_time_used}
	for k in [
		"pattern_id",
		"material_ids",
		"materials",
		"catalyst_id",
		"catalyst",
		"catalyst_ids",
		"current_market",
		"art_def",
		"altar_level_eff",
		"seat_hall_success"
	]:
		if params.has(k):
			opts[k] = params[k]

	var ev_start: int = s._events.size()
	var r: Dictionary = s.talismans.begin_sealing(s.player, s.sheet(), tier, art_id, opts)
	if not bool(r.ok):
		return _multi_fail(
			str(r.get("code", "")),
			str(r.get("reason", "")),
			[str(r.message)],
			{"preview": Dictionary(r.get("preview", {}))}
		)

	var sj: Dictionary = s.player.sealing_job as Dictionary
	var planned: int = int(sj.get("seasons_remaining", 2))
	s._bulk_begin(planned)
	_init_multi_run(
		s,
		"seal_phu_bao",
		planned,
		0,
		bool(params.get("lifespan_warn_acknowledged", false)),
		{"current_market": str(params.get("current_market", ""))}
	)
	(
		s
		. _emit_event(
			"sealing_started",
			{
				"tier": tier,
				"sealed_art_id": art_id,
				"sealed_element": str(sj.get("sealed_element", "")),
				"pattern_id": str(sj.get("pattern_id", "")),
				"seasons_remaining": planned,
				"reserved_ink": int(sj.get("reserved_ink", 0)),
				"reserved_items": Array(sj.get("reserved_items", [])).duplicate(),
			}
		)
	)
	s.sync_player()
	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "seal_phu_bao",
		"planned_seasons": planned,
		"elapsed_seasons": 0,
		"seasons_spent": 0,
		"sealing_job": Character.normalize_sealing_job(sj),
		"preview": Dictionary(r.get("preview", {})),
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": [str(r.message)],
	}


## Latches a player Stop request (Z5 Stop / Esc / gamepad B; hud.md:642-644) applied at the next
## season boundary of an active stepped multi-season command.
## Action.
static func multi_latch_stop(s: Object) -> void:
	s._multi_stop_latched = true


## Advances an active stepped multi-season command by one season (time-and-turn.md Rules 7 & 8,
## talismans.md Rule 5d & States Table 1). Preserves Formula I `_bulk_left`/`_bulk_share` across steps.
## Action. Returns {ok, done, paused, stop_reason, done_reason, elapsed_seasons, planned_seasons, ...};
## a frontend calls it through run() (ADR-0006).
static func multi_step(s: Object, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = s._guard(false)
	if not bool(g.ok):
		var gr: String = s._guard_reason(g)
		return _multi_fail(gr, gr, Array(g.get("lines", [])), {"done": true, "stop_reason": gr, "done_reason": ""})
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "closed_door":
		return _multi_step_closed_door(s, opts)
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_step_retreat_until_ripe(s, opts)
	if (
		s._multi_run.is_empty()
		or str(s._multi_run.get("kind", "")) != "seal_phu_bao"
		or not (s.player.sealing_job is Dictionary)
	):
		return _multi_fail(
			"no_multi_run",
			"no active stepped multi-season run",
			["No active stepped multi-season run."],
			{"done": true, "stop_reason": "no_multi_run", "done_reason": ""}
		)
	if bool(s._multi_run.get("paused", false)):
		return _multi_fail(
			"multi_paused",
			"stepped run is paused; call multi_continue() or multi_end()",
			["Stepped sealing run is paused; continue or cancel first."],
			{
				"done": false,
				"paused": true,
				"stop_reason": str(s._multi_run.get("stop_reason", "")),
				"done_reason": str(s._multi_run.get("done_reason", "")),
			}
		)
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _multi_fail(
			"look_only_lock",
			str(blk.get("kind", "event")),
			[str(blk.get("reason", "Locked while a blocking decision is waiting."))],
			{"done": false, "paused": true, "stop_reason": "blocking_event", "done_reason": ""}
		)
	if bool(opts.get("player_stop", false)):
		s._multi_stop_latched = true

	var ev_start: int = s._events.size()
	var job: Dictionary = s.player.sealing_job as Dictionary
	if bool(job.get("pending_resolution", false)):
		return finish_sealing_step(s, ev_start, 0, [])

	var realm_before: int = s.player.realm_index
	var rem_before: int = int(job.get("seasons_remaining", 1))
	var p: Dictionary = s._pass_season("")
	s._multi_run["elapsed_seasons"] = int(s._multi_run.get("elapsed_seasons", 0)) + 1
	_record_digest_events(s, Array(p.get("news", [])))
	var lines: Array = s._news_lines(Array(p.get("news", [])))

	if bool(p.get("died", false)) or s.life_over or not s.player.alive:
		var elapsed_d: int = int(s._multi_run.get("elapsed_seasons", 0))
		var planned_d: int = int(s._multi_run.get("planned_seasons", elapsed_d))
		s._multi_run = {}
		s._multi_stop_latched = false
		s._bulk_end()
		lines.append_array(s.death_lines())
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "death",
			"done_reason": "death",
			"elapsed_seasons": elapsed_d,
			"planned_seasons": planned_d,
			"seasons_spent": 1,
			"sealing_job": null,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	var rem_after: int = maxi(0, rem_before - 1)
	job["seasons_remaining"] = rem_after
	if rem_after == 0:
		job["pending_resolution"] = true
	s.sync_player()

	lines.append_array(_drain_seclusion_wakeups(s, opts))
	var bchk: Dictionary = _evaluate_multi_boundary_stops(s, realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	if stop_reason != "":
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = stop_reason
		s.sync_player()
		s._bump_state_revision()
		return _sealing_step_result(s, ev_start, false, true, stop_reason, "", rem_after, 1, lines, bchk)
	if bool(job.get("pending_resolution", false)):
		return finish_sealing_step(s, ev_start, 1, lines, bchk)
	s._bump_state_revision()
	return _sealing_step_result(s, ev_start, false, false, "", "", rem_after, 1, lines, bchk)


## Resumes a paused stepped multi-season run (`retreat_until_ripe` or `seal_phu_bao`) or a detached
## persisted `sealing_job` after reload (time-and-turn.md Rules 7 & 8, talismans.md Rule 5d).
## Preserves edge-trigger latches and never re-triggers closed-door Season-1 warm-up.
## Action. Returns {ok, done, paused, stop_reason, seasons_spent, ...}; a frontend calls it through run() (ADR-0006).
static func multi_continue(s: Object) -> Dictionary:
	var g: Dictionary = s._guard(false)
	if not bool(g.ok):
		var gr: String = s._guard_reason(g)
		return _multi_fail(gr, gr, Array(g.get("lines", [])), {"done": true, "stop_reason": gr, "done_reason": ""})
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _multi_fail(
			"look_only_lock",
			str(blk.get("kind", "event")),
			[str(blk.get("reason", "Resolve the pending decision before continuing."))],
			{"done": false, "paused": true, "stop_reason": "blocking_event", "done_reason": ""}
		)
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "closed_door":
		return _multi_continue_closed_door(s)
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_continue_retreat_until_ripe(s)
	if not (s.player.sealing_job is Dictionary):
		return _multi_fail(
			"no_multi_run",
			"no paused multi-season job to continue",
			["No paused multi-season job to continue."],
			{"done": true, "stop_reason": "no_multi_run", "done_reason": ""}
		)
	var job: Dictionary = s.player.sealing_job as Dictionary
	var ev_start: int = s._events.size()
	var rem: int = int(job.get("seasons_remaining", 0))
	if bool(job.get("pending_resolution", false)) or rem <= 0:
		job["pending_resolution"] = true
		return finish_sealing_step(s, ev_start, 0, [])

	if s._multi_run.is_empty():
		var total_planned: int = maxi(rem, s.talismans.phu_bao_seasons_for(clampi(int(job.get("tier", 2)), 2, 4)))
		s._bulk_begin(rem)
		_init_multi_run(s, "seal_phu_bao", total_planned, maxi(0, total_planned - rem), true, {"current_market": ""})
	else:
		s._multi_run["paused"] = false
		s._multi_run["stop_reason"] = ""
		s._multi_stop_latched = false
	s._bump_state_revision()
	return _sealing_step_result(
		s, ev_start, false, false, "", "", rem, 0, ["Resumed Phù Bảo sealing (%d season(s) remaining)." % rem]
	)


## Explicitly cancels an active Phù Bảo `sealing_job` (works whether `_multi_run` is attached OR
## detached after save/reload, including at `pending_resolution == true` BEFORE `Drawn`).
## Transitions to `Cancelled`: restores `reserved_ink` onto both `player.linh_thach` and
## `p_rec["linh_thach"]`, unflags & re-merges `reserved_items` by `stack_key`, clears `sealing_job = null`,
## burns `0` ink, and applies `0` `Sealing Exhaustion`.
## Action. Returns {ok, restored_ink, restored_items, seasons_spent: 0, lines, events};
## a frontend calls it through run() (ADR-0006).
static func cancel_sealing_job(s: Object, opts: Dictionary = {}) -> Dictionary:
	var g: Dictionary = s._guard(false)
	if not bool(g.ok):
		var gr: String = s._guard_reason(g)
		return _multi_fail(gr, gr, Array(g.get("lines", [])), {"restored_ink": 0, "restored_items": []})
	if bool(opts.get("enforce_look_only", false)):
		var blk: Dictionary = s.pending_blocker()
		if str(blk.get("kind", "none")) != "none":
			return _multi_fail(
				"look_only_lock",
				str(blk.get("kind", "event")),
				[str(blk.get("reason", "Locked while a blocking decision is waiting."))],
				{"restored_ink": 0, "restored_items": []}
			)
	if not (s.player.sealing_job is Dictionary):
		return _multi_fail(
			"no_sealing_job",
			"no active sealing job",
			["No active Phù Bảo sealing job to cancel."],
			{"restored_ink": 0, "restored_items": []}
		)
	return multi_end(s, {"cancel_sealing": true})


static func _lifespan_warn_share(s: Object) -> float:
	if s.gd != null and s.gd.registry != null and s.gd.registry.has_file("session_advisor"):
		return float(s.gd.file("session_advisor").get("lifespan_warn_share", 0.10))
	return float(s.gd.session().get("lifespan_warn_share", 0.10)) if s.gd != null else 0.10


static func _drain_seclusion_wakeups(s: Object, opts: Dictionary) -> Array:
	var lines: Array = []
	if s.life_over:
		return lines
	if (
		not s.has_pending_event()
		and not s.has_pending_mercy()
		and s.db != null
		and s.templates != null
		and s.validator != null
	):
		var fu: Dictionary = InteractionService.pop_due_followup(s.db, s.season_index())
		if not fu.is_empty():
			var fu_npc: Dictionary = s.db.get_record("people", str(fu.get("npc_id", "")))
			if not fu_npc.is_empty() and bool(fu_npc.get("alive", false)):
				var ctx: Dictionary = s.event_context()
				var raw_fu: Dictionary = s.templates.generate_for_npc(
					ctx, fu_npc, s.rng, str(fu.get("template_id", ""))
				)
				if not raw_fu.is_empty():
					var norm_fu: Dictionary = s.validator.normalize(
						raw_fu, ctx, s.rng, str(raw_fu.source), {"env": s.templates.env_from_ctx(ctx, fu_npc)}
					)
					if bool(norm_fu.ok):
						s.pending_event = norm_fu.event
						s.pending_meta = {
							"source": str(norm_fu.event.source), "warnings": norm_fu.warnings, "llm_error": ""
						}
						lines.append("*** EVENT: %s ***" % str(s.pending_event.get("title", "event")))
	if not s.has_pending_event() and not s.has_pending_mercy() and s.event_engine != null:
		var next_ev: Dictionary = s.event_engine.drain_queue(
			s.player, s.sheet(), s.rng, s.year, s.season, s._event_extras()
		)
		if not next_ev.is_empty():
			lines.append_array(s._activate_engine_event(next_ev, {"queued": true}))
	if (
		opts.has("boundary_event")
		and opts["boundary_event"] is Dictionary
		and not (opts["boundary_event"] as Dictionary).is_empty()
		and not s.has_pending_event()
	):
		lines.append_array(
			s._activate_engine_event(
				(opts["boundary_event"] as Dictionary).duplicate(true), {"source": "boundary_trigger"}
			)
		)
	return lines


static func _effective_wake_prefs(s: Object, opts: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULT_RETREAT_WAKE_PREFS.duplicate()
	if s != null and "retreat_wake_prefs" in s:
		var sp_v: Variant = s.get("retreat_wake_prefs")
		if sp_v is Dictionary:
			for k in out.keys():
				if (sp_v as Dictionary).has(k):
					out[k] = bool((sp_v as Dictionary)[k])
	if opts.get("retreat_wake_prefs") is Dictionary:
		var op: Dictionary = opts["retreat_wake_prefs"] as Dictionary
		for k in out.keys():
			if op.has(k):
				out[k] = bool(op[k])
	return out


## Pure shared 6-stream upkeep projector for [SessionMultiRunner] wake stops and [AdvisorFocus]
## (WB-P1-05, Codex #11). Projects Residence rent, Cave Abode, MapWorks, Own-Ground Great Project,
## Formations, Spirit Beasts, and Spirit Insect Colonies across the next [param seasons_n] season(s)
## without gating Abode/MapWorks on `s.knowledge != null`, honoring `rent_paid_season`, `claim_season`,
## `hatched_this_season`, `evolved_this_season`, and `prepaid_feed_lt` exceptions.
## Returns `{total_lt, streams, residence_lt, abode_lt, works_lt, formations_lt, beasts_lt, colonies_lt, gp_lt}`.
static func estimate_next_season_upkeep(s: Object, seasons_n: int = 1) -> Dictionary:
	var residence_lt: int = 0
	var abode_lt: int = 0
	var works_lt: int = 0
	var formations_lt: int = 0
	var beasts_lt: int = 0
	var colonies_lt: int = 0
	var gp_lt: int = 0
	var n_s: int = maxi(0, seasons_n)
	if n_s <= 0 or s == null or s.db == null or s.player == null or s.gd == null:
		return {
			"total_lt": 0,
			"streams": {
				"residence": 0,
				"abode": 0,
				"works": 0,
				"formations": 0,
				"beasts": 0,
				"colonies": 0,
				"gp": 0,
			},
			"residence_lt": 0,
			"abode_lt": 0,
			"works_lt": 0,
			"formations_lt": 0,
			"beasts_lt": 0,
			"colonies_lt": 0,
			"gp_lt": 0,
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var now_s: int = s.season_index()
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var tho_purity: float = c.linh_can.purity("tho") if c.linh_can != null else 0.0
	var mw_cfg: Dictionary = MapWorks.cfg(gd)
	var work_cut: float = clampf(tho_purity * float(mw_cfg.get("tho_upkeep_cut_per_purity", 0.004)), 0.0, 0.9)

	# Stream 1 & 3: Residence rent + MapWorks (Layer 1 & Layer 2) across all places (NOT gated on s.knowledge!).
	var found_rented_res: bool = false
	var works_per_s: int = 0
	for p in db.all("places"):
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		var qi_v: Variant = pd.get("qi", null)
		if not (qi_v is Dictionary) or (qi_v as Dictionary).is_empty():
			continue
		var p_qi: Dictionary = qi_v as Dictionary
		if not found_rented_res:
			var res_map_v: Variant = p_qi.get("residences", null)
			if res_map_v is Dictionary and (res_map_v as Dictionary).has(c.id):
				var res: Dictionary = Dictionary((res_map_v as Dictionary)[c.id])
				if not res.is_empty() and not bool(res.get("own", false)):
					found_rented_res = true
					var rent_s: int = maxi(0, int(res.get("rent", 0)))
					var rent_count: int = (
						maxi(0, n_s - 1) if int(res.get("rent_paid_season", -1)) == now_s else n_s
					)
					residence_lt = rent_s * rent_count
		var sets: Array = []
		if p_qi.has("layer1") and p_qi["layer1"] is Dictionary and (p_qi["layer1"] as Dictionary).has(c.id):
			sets.append([1, p_qi["layer1"][c.id]])
		if p_qi.has("layer2") and p_qi["layer2"] is Dictionary and MapWorks.holds(db, c, pd):
			sets.append([2, p_qi["layer2"]])
		for pair in sets:
			var layer: int = int(pair[0])
			var works: Dictionary = pair[1] as Dictionary
			for wid in works.keys():
				var w_entry: Dictionary = Dictionary(works[wid])
				var w_def: Dictionary = MapWorks.work(gd, str(wid))
				if (
					str(w_def.get("kind", "")) != "upkept"
					or str(w_entry.get("by", "")) == ProvinceBuildings.BY
					or (layer == 1 and bool(w_entry.get("left", false)))
				):
					continue
				var lv_b: int = int(w_entry.get("level", 0))
				if layer == 1:
					lv_b = CaveAbode.eff_level(gd, p_qi, c.id, "w:%s" % str(wid), lv_b, 0)
				if lv_b <= 0:
					continue
				var per: float = (
					float(w_def.upkeep_site_frac) * float(pd.site.base_output)
					if (w_def.has("upkeep_site_frac") and pd.has("site"))
					else float(w_def.get("upkeep", 0))
				)
				var raw_bill: float = snappedf(per * float(lv_b) * ((1.0 - work_cut) if layer == 1 else 1.0), 0.000001)
				if raw_bill > 0.0:
					works_per_s += maxi(1, int(ceil(raw_bill)))
	works_lt = works_per_s * n_s

	# Stream 2 & 6: Cave Abode + Own-Ground Great Project at home_id.
	if c.home_id != "":
		var home_p: Dictionary = db.peek_record("places", c.home_id)
		var home_qi_v: Variant = home_p.get("qi", null)
		if home_qi_v is Dictionary and not (home_qi_v as Dictionary).is_empty():
			var hrec: Dictionary = CaveAbode.home_rec(home_qi_v as Dictionary, c.id)
			if not hrec.is_empty() and CaveAbode.is_abode(hrec):
				var ab_s: int = maxi(0, CaveAbode.grade_upkeep(gd, CaveAbode.grade_of(hrec), c.realm_index, tho_purity))
				var ab_count: int = maxi(0, n_s - 1) if bool(hrec.get("claim_season", false)) else n_s
				abode_lt = ab_s * ab_count
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE) and db.count(GreatProjects.TABLE) > 0:
			var gp_rec: Dictionary = GreatProjects.place_record(db, c.home_id)
			if not gp_rec.is_empty() and str(gp_rec.get("owner_player_id", "")) == c.id and int(gp_rec.get("stage", 0)) > 0:
				var gp_bd: Dictionary = GreatProjects.upkeep_breakdown(
					gd,
					str(gp_rec.get("kind", "")),
					int(gp_rec.get("stage", 0)),
					int(gp_rec.get("refinement", 0)),
					true,
					tho_purity
				)
				gp_lt = maxi(0, int(roundf(float(gp_bd.get("total", 0.0))))) * n_s

	# Stream 4: Yearly Formations upkeep.
	if s.formations != null:
		var yearly_ticks: int = int((int(s.season) + n_s) / spy)
		formations_lt = maxi(0, int(s.formations.upkeep(c))) * yearly_ticks

	# Stream 5: Spirit Beasts & Spirit Insect Colonies (honoring hatched/evolved/prepaid exceptions).
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	for raw_b in bk.owned_peek(c):
		var b: Dictionary = raw_b as Dictionary
		var b_per_s: int = maxi(0, int(bk.beast_feed_season(c, b)))
		var b_count: int = maxi(0, n_s - 1) if bool(b.get("hatched_this_season", false)) else n_s
		var prepaid_s: int = maxi(0, int(b.get("prepaid_feed_seasons", 0)))
		var billed_s: int = maxi(0, b_count - prepaid_s)
		beasts_lt += b_per_s * billed_s

	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var mode: String = str(col.get("mode", "maintain"))
		if mode == "dormant":
			continue
		var c_count: int = (
			maxi(0, n_s - 1)
			if (bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)))
			else n_s
		)
		if c_count <= 0:
			continue
		if mode == "maintain":
			var m_total: int = maxi(0, int(ck.maintain_feed(c, col))) * c_count
			colonies_lt += maxi(0, m_total - maxi(0, int(col.get("prepaid_feed_lt", 0))))
		else:
			var plan: Dictionary = ck.plan_auto_feed(c, col)
			colonies_lt += maxi(0, int(plan.get("stone_due", 0))) * c_count

	var total_lt: int = residence_lt + abode_lt + works_lt + formations_lt + beasts_lt + colonies_lt + gp_lt
	return {
		"total_lt": total_lt,
		"streams": {
			"residence": residence_lt,
			"abode": abode_lt,
			"works": works_lt,
			"formations": formations_lt,
			"beasts": beasts_lt,
			"colonies": colonies_lt,
			"gp": gp_lt,
		},
		"residence_lt": residence_lt,
		"abode_lt": abode_lt,
		"works_lt": works_lt,
		"formations_lt": formations_lt,
		"beasts_lt": beasts_lt,
		"colonies_lt": colonies_lt,
		"gp_lt": gp_lt,
	}


static func _estimate_upcoming_upkeep_lt(s: Object) -> int:
	return int(estimate_next_season_upkeep(s, 1).get("total_lt", 0))


static func _check_pre_bill_upkeep_shortfall(s: Object, opts: Dictionary) -> Dictionary:
	var prefs: Dictionary = _effective_wake_prefs(s, opts)
	if not bool(prefs.get("upkeep_shortfall", true)):
		return {"stop_reason": "", "wake_detail": {}}
	var upk: Dictionary = estimate_next_season_upkeep(s, 1)
	var next_due: int = int(upk.get("total_lt", 0))
	if next_due <= 0 or s.player.linh_thach >= next_due:
		s._multi_run["wake_upkeep_armed"] = true
		return {"stop_reason": "", "wake_detail": {}}
	if bool(s._multi_run.get("wake_upkeep_armed", true)):
		s._multi_run["wake_upkeep_armed"] = false
		var sf_pre: int = maxi(0, next_due - int(s.player.linh_thach))
		return {
			"stop_reason": "upkeep_shortfall",
			"wake_detail": {
				"due_lt": next_due,
				"have_lt": s.player.linh_thach,
				"projected_lt": next_due,
				"shortfall_lt": sf_pre,
				"streams": Dictionary(upk.get("streams", {})).duplicate(true),
			},
		}
	return {"stop_reason": "", "wake_detail": {}}


static func _check_opt_in_wake_stops(s: Object, opts: Dictionary) -> Dictionary:
	var prefs: Dictionary = _effective_wake_prefs(s, opts)
	var cur_s: int = s.season_index()
	var sh: StatSheet = s.sheet()
	var hd_thr: float = heart_demon_wake_threshold(s.gd)

	# Always maintain heart_demon arming state so re-entry below threshold re-arms cleanly.
	if s.player.tam_ma < hd_thr:
		s._multi_run["wake_heart_demon_armed"] = true

	# 1. Heart Demon threshold (>= heart_demon_wake_threshold, edge-triggered)
	if bool(prefs.get("heart_demon", true)):
		if bool(s._multi_run.get("wake_heart_demon_armed", false)) and s.player.tam_ma >= hd_thr:
			s._multi_run["wake_heart_demon_armed"] = false
			return {
				"stop_reason": "heart_demon",
				"wake_detail": {
					"tam_ma": float(s.player.tam_ma),
					"threshold": hd_thr,
					"recommended_action": "meditate_heart_demon",
					"text_key": "ui.seclusion.wake_heart_demon",
					"params": {
						"tam_ma": int(roundf(float(s.player.tam_ma))),
						"threshold": int(roundf(hd_thr)),
					},
				},
			}

	# 2. Quest deadline (edge-triggered when seasons_until_deadline <= remaining_seasons_with_travel)
	if bool(prefs.get("quest_deadline", true)) and s.quests != null:
		var q_fired: Dictionary = Dictionary(s._multi_run.get("wake_quest_fired", {}))
		var act_qs: Array = s.quests.active_quests(s.player.id)
		act_qs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		var plan_fn := func(from_id: String, to_id: String) -> Dictionary:
			var leg: Dictionary = QuestRules.estimate_travel_seasons_to(
				from_id,
				to_id,
				s.gd,
				s.db,
				s.knowledge,
				s.season_time_used if from_id == s.player.location_id else 0.0,
				cur_s,
				s.player,
				sh
			)
			if not bool(leg.get("reachable", false)):
				return {"ok": false, "inaccessible": true, "reason": str(leg.get("reason", "unreachable"))}
			return {"ok": true, "seasons": float(leg.get("exact_seasons", leg.get("seasons", 0.0)))}
		for raw_q in act_qs:
			if not (raw_q is Dictionary):
				continue
			var q: Dictionary = raw_q as Dictionary
			var qid: String = str(q.get("id", ""))
			if qid == "" or q_fired.has(qid) or not q.has("deadline_season"):
				continue
			var dl_s: int = int(q.get("deadline_season", -1))
			if dl_s < 0:
				continue
			var est: Dictionary = QuestRules.estimate_remaining_seasons(s.db, s.player, q, plan_fn, s.gd, {}, cur_s)
			var until_dl: int = int(est.get("seasons_until_deadline", dl_s - cur_s))
			var rem_with_travel: int = maxi(1, int(est.get("total_seasons", 1)))
			if until_dl <= rem_with_travel:
				q_fired[qid] = true
				s._multi_run["wake_quest_fired"] = q_fired
				var q_title: String = str(q.get("title", q.get("name", qid)))
				return {
					"stop_reason": "quest_deadline",
					"wake_detail": {
						"quest_id": qid,
						"quest_name": q_title,
						"seasons_until_deadline": until_dl,
						"seasons_left": until_dl,
						"remaining_seasons": rem_with_travel,
					},
				}

	# 3. Watched auction opening within max(1, arrival_seasons) using Travel.estimate_journey_risk (WB-P1-07)
	if bool(prefs.get("watched_auction", true)) and s.db != null and s.db.count(_MarketAuctions.TABLE) > 0:
		var a_fired: Dictionary = Dictionary(s._multi_run.get("wake_auction_fired", {}))
		var aucs: Array = s.db.all(_MarketAuctions.TABLE).duplicate()
		aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		for raw_a in aucs:
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			if not bool(auc.get("watched", false)):
				continue
			var ast: String = str(auc.get("status", ""))
			if ast != "announced" and ast != "open":
				continue
			var aid: String = str(auc.get("id", ""))
			if aid == "" or a_fired.has(aid):
				continue
			var fire_s: int = int(auc.get("fire_season", -1))
			if fire_s < 0:
				continue
			var until_open: int = fire_s - cur_s
			var venue_id: String = str(auc.get("place_id", ""))
			var lead: int = 1
			if venue_id != "" and venue_id != s.player.location_id:
				var est_j: Dictionary = Travel.estimate_journey_risk(
					s.db,
					s.player,
					s.player.location_id,
					venue_id,
					"ground",
					{"current_abs_season": cur_s},
					s.gd,
					sh,
					s.knowledge,
					s.season_time_used
				)
				if bool(est_j.get("ok", false)):
					var arr_s: int = int(
						est_j.get(
							"arrival_seasons",
							maxi(1, int(ceil(float(est_j.get("seasons", 1.0)) + s.season_time_used - 1e-9)))
						)
					)
					lead = maxi(1, arr_s)
			if until_open <= lead and (until_open >= 0 or ast == "open"):
				a_fired[aid] = true
				s._multi_run["wake_auction_fired"] = a_fired
				var venue_name: String = (
					str(s.db.peek_record("places", venue_id).get("name", venue_id))
					if (s.db != null and venue_id != "")
					else ""
				)
				return {
					"stop_reason": "watched_auction",
					"wake_detail": {
						"auction_id": aid,
						"place_id": venue_id,
						"place_name": venue_name,
						"venue": venue_name,
						"seasons_until_open": until_open,
						"lead_seasons": lead,
					},
				}

	# 4. Upkeep shortfall across all 6 streams before next upkeep tick would degrade/evict
	if bool(prefs.get("upkeep_shortfall", true)):
		var upk: Dictionary = estimate_next_season_upkeep(s, 1)
		var next_due: int = int(upk.get("total_lt", 0))
		if next_due <= 0 or s.player.linh_thach >= next_due:
			s._multi_run["wake_upkeep_armed"] = true
		elif bool(s._multi_run.get("wake_upkeep_armed", true)):
			s._multi_run["wake_upkeep_armed"] = false
			var sf_opt: int = maxi(0, next_due - int(s.player.linh_thach))
			return {
				"stop_reason": "upkeep_shortfall",
				"wake_detail": {
					"due_lt": next_due,
					"have_lt": s.player.linh_thach,
					"projected_lt": next_due,
					"shortfall_lt": sf_opt,
					"streams": Dictionary(upk.get("streams", {})).duplicate(true),
				},
			}

	# 5. Open secret realm (opt-in, edge-triggered)
	if bool(prefs.get("open_secret_realm", false)) and s.db != null:
		var sr_fired: Dictionary = Dictionary(s._multi_run.get("wake_secret_realm_fired", {}))
		var places: Array = s.db.all("places").duplicate()
		places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		for raw_p in places:
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not p.has("cycle") or not bool(p.get("open", false)):
				continue
			var pid: String = str(p.get("id", ""))
			if pid == "" or sr_fired.has(pid):
				continue
			if bool(p.get("hidden", false)) and s.knowledge != null and not s.knowledge.knows_place(pid):
				continue
			sr_fired[pid] = true
			s._multi_run["wake_secret_realm_fired"] = sr_fired
			return {"stop_reason": "open_secret_realm", "wake_detail": {"place_id": pid, "place_name": str(p.get("name", pid))}}
		for cyc in EvergreenWorldCycles.get_active_cycles(s.db, cur_s, EvergreenWorldCycles.CYCLE_SECRET_REALM):
			if not (cyc is Dictionary):
				continue
			var cd: Dictionary = cyc as Dictionary
			var pid2: String = str(cd.get("place_id", cd.get("site_id", "")))
			if pid2 == "" or sr_fired.has(pid2):
				continue
			sr_fired[pid2] = true
			s._multi_run["wake_secret_realm_fired"] = sr_fired
			return {
				"stop_reason": "open_secret_realm",
				"wake_detail": {"place_id": pid2, "place_name": str(cd.get("place_name", pid2))},
			}

	# 6. Ripe herb (opt-in, edge-triggered; skipped for retreat_until_ripe which has native recipe-ripe completion)
	if bool(prefs.get("ripe_herb", false)) and str(s._multi_run.get("kind", "")) != "retreat_until_ripe":
		var rh_fired: Dictionary = Dictionary(s._multi_run.get("wake_ripe_herb_fired", {}))
		var owned_items: Array = s.db.items_of(s.player.id).duplicate()
		owned_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		for raw_it in owned_items:
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) != "herb" or int(it.get("plot", -1)) < 0:
				continue
			var iid: String = str(it.get("id", ""))
			if iid == "" or rh_fired.has(iid):
				continue
			var hdef: Dictionary = s.gd.herb(str(it.get("template", "")))
			var mat_y: float = maxf(0.0, float(hdef.get("mature_years", 1.0)))
			if float(it.get("age", 0.0)) >= mat_y - 1e-9:
				rh_fired[iid] = true
				s._multi_run["wake_ripe_herb_fired"] = rh_fired
				return {
					"stop_reason": "ripe_herb",
					"wake_detail": {
						"item_id": iid,
						"template": str(it.get("template", "")),
						"herb_name": str(hdef.get("name", it.get("name", it.get("template", "")))),
						"age": float(it.get("age", 0.0)),
					},
				}

	return {"stop_reason": "", "wake_detail": {}}


## Triggers the decoupled Post-Seclusion Emergence hook on `event_engine` (if available) when exiting
## `>= post_seclusion_emergence_min_seasons` seasons (`>= 3` years) of closed-door / retreat seclusion.
## Checks blockers BEFORE calling `trigger_post_seclusion_emergence` (Codex #02, #07, Opus P1-1)
## and marks `emergence_fired` ONLY after an event is actually delivered or queued.
static func maybe_trigger_post_seclusion_emergence(s: Object, elapsed_seasons: int, lines: Array) -> Dictionary:
	if s == null or s.gd == null:
		return {}
	var min_s: int = post_seclusion_emergence_min_seasons(s.gd)
	if elapsed_seasons < min_s:
		return {}
	if (
		s.life_over
		or s.player == null
		or not s.player.alive
		or s.playthrough_status != KarmicRules.STATUS_ACTIVE
		or s.event_engine == null
	):
		return {}
	if (
		s.has_pending_event()
		or s.has_pending_mercy()
		or not s.pending_perk_offer.is_empty()
		or s.has_pending_way_glimpse()
	):
		return {}
	if not s._multi_run.is_empty() and bool(s._multi_run.get("emergence_fired", false)):
		return {}
	var em_opts: Dictionary = s._event_extras({"seclusion_seasons": elapsed_seasons}).merged(
		{
			"year": s.year,
			"season": s.season,
			"sheet": s.sheet(),
			"rng": s.rng,
			"has_pending": s.has_pending_event() or s.has_pending_mercy(),
			"min_seasons": min_s,
		},
		true
	)
	var em_res: Dictionary = s.event_engine.trigger_post_seclusion_emergence(s.player, elapsed_seasons, em_opts)
	var ev_v: Variant = em_res.get("event", em_res if em_res.has("choices") else {})
	var delivered: bool = false
	if ev_v is Dictionary and not (ev_v as Dictionary).is_empty():
		lines.append_array(
			s._activate_engine_event((ev_v as Dictionary).duplicate(true), {"source": "post_seclusion_emergence"})
		)
		delivered = true
	elif bool(em_res.get("queued", false)):
		delivered = true
	if delivered and not s._multi_run.is_empty():
		s._multi_run["emergence_fired"] = true
	return em_res


static func _evaluate_multi_boundary_stops(s: Object, realm_before: int, opts: Dictionary) -> Dictionary:
	var stop_reason: String = ""
	var wake_detail: Dictionary = {}
	var ls_triggered: bool = false
	var ls_reset: bool = false
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, s.sheet()).total)
	var ls_warn: bool = ls_total <= 0.0 or (ls_total - s.player.age) / ls_total <= _lifespan_warn_share(s) + 1e-9
	var was_bn: bool = bool(s._multi_run.get("was_at_bottleneck", false))
	var now_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
	var suppress_bn: bool = (
		bool(s._multi_run.get("suppress_bottleneck_stop", false))
		and bool(s._multi_run.get("started_at_bottleneck", false))
	)
	s._multi_run["was_at_bottleneck"] = now_bn

	if s.player.vitality >= 0.50:
		s._multi_run["health_stop_armed"] = true
	if (not ls_warn) and not bool(s._multi_run.get("lifespan_warn_armed", true)):
		s._multi_run["lifespan_warn_armed"] = true
		ls_reset = true

	if (
		s.has_pending_event()
		or s.has_pending_mercy()
		or not s.pending_perk_offer.is_empty()
		or s.has_pending_way_glimpse()
	):
		stop_reason = "blocking_event"
	elif bool(opts.get("fight_triggered", false)):
		stop_reason = "fight"
	elif s.player.realm_index > realm_before or bool(opts.get("breakthrough_triggered", false)):
		stop_reason = "breakthrough"
	elif (not suppress_bn) and (not was_bn) and now_bn:
		stop_reason = "bottleneck"
	elif bool(s._multi_run.get("lifespan_warn_armed", false)) and ls_warn:
		stop_reason = "lifespan_warning"
		s._multi_run["lifespan_warn_armed"] = false
		ls_triggered = true
	elif bool(s._multi_run.get("health_stop_armed", true)) and s.player.vitality < 0.50:
		stop_reason = "health_below_half"
		s._multi_run["health_stop_armed"] = false
	elif s._multi_stop_latched:
		stop_reason = "player_stop"
		s._multi_stop_latched = false
	else:
		var wchk: Dictionary = _check_opt_in_wake_stops(s, opts)
		stop_reason = str(wchk.get("stop_reason", ""))
		wake_detail = Dictionary(wchk.get("wake_detail", {}))
	return {
		"stop_reason": stop_reason,
		"wake_detail": wake_detail,
		"lifespan_warn_triggered": ls_triggered,
		"lifespan_warn_reset": ls_reset,
	}


# --- Stepped Closed-Door Cultivation (`closed_door`, time-and-turn.md Rule 7, MP-03) --


static func _closed_door_step_result(
	s: Object,
	ev_start: int,
	done: bool,
	paused: bool,
	stop_reason: String,
	done_reason: String,
	elapsed: int,
	planned: int,
	start_age: float,
	total_tu_vi: float,
	total_stages: int,
	seasons_spent: int,
	digest: Dictionary,
	lines: Array,
	bchk: Dictionary = {},
	include_ls: bool = true,
	retained_tu_vi: float = -1.0,
	discarded_tu_vi: float = -1.0
) -> Dictionary:
	var eff_retained: float = (
		retained_tu_vi
		if retained_tu_vi >= 0.0
		else (float(s._multi_run.get("retained_tu_vi", total_tu_vi)) if not s._multi_run.is_empty() else total_tu_vi)
	)
	var eff_discarded: float = (
		discarded_tu_vi
		if discarded_tu_vi >= 0.0
		else (
			float(s._multi_run.get("discarded_tu_vi", maxf(0.0, total_tu_vi - eff_retained)))
			if not s._multi_run.is_empty()
			else maxf(0.0, total_tu_vi - eff_retained)
		)
	)
	var out := {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "closed_door",
		"done": done,
		"paused": paused,
		"stop_reason": stop_reason,
		"done_reason": done_reason,
		"elapsed_seasons": elapsed,
		"seasons_elapsed": elapsed,
		"years_elapsed": s.player.age - start_age,
		"planned_seasons": planned,
		"seasons_spent": seasons_spent,
		"total_tu_vi": total_tu_vi,
		"retained_tu_vi": eff_retained,
		"discarded_tu_vi": eff_discarded,
		"total_stages": total_stages,
		"stages_gained": total_stages,
		"digest": digest,
		"events": s._events.slice(ev_start).duplicate(true) if ev_start >= 0 else [],
		"lines": lines,
	}
	if done:
		var uniq_ev: int = int(
			bchk.get("unique_world_events", Dictionary(s._multi_run.get("digest_all_unique_ids", {})).size())
		)
		out["completion_summary"] = _build_completion_summary(
			eff_retained, eff_discarded, total_stages, uniq_ev, elapsed
		)
	if include_ls:
		out["lifespan_warn_triggered"] = bool(bchk.get("lifespan_warn_triggered", false))
		out["lifespan_warn_reset"] = bool(bchk.get("lifespan_warn_reset", false))
	if bchk.get("wake_detail") is Dictionary and not (bchk["wake_detail"] as Dictionary).is_empty():
		out["wake_detail"] = (bchk["wake_detail"] as Dictionary).duplicate(true)
	return out


static func _closed_door_summary_line(s: Object, elapsed: int, retained_tu_vi: float, total_stages: int) -> String:
	var spy: float = float(maxi(1, int(s.gd.cultivation_rules().seasons_per_year)))
	return (
		"Bế quan %.1f năm: +%.0f tu vi (x%s efficiency)%s. Now %s, age %d."
		% [
			float(elapsed) / spy,
			retained_tu_vi,
			str(s.gd.cultivation_rules().closed_door_efficiency),
			(", +%d stage(s)" % total_stages) if total_stages > 0 else "",
			s.gd.realm_label(s.player.realm_index, s.player.stage),
			int(s.player.age),
		]
	)


static func _multi_begin_closed_door(s: Object, params: Dictionary) -> Dictionary:
	var v: Dictionary = validate_retreat_entry(s, {"allow_at_bottleneck": false})
	if not bool(v.ok):
		return v
	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var max_y: int = maxi(1, int(s.gd.session().closed_door.max_years))
	var req_years: int = clampi(int(params.get("years", 5)), 1, max_y)
	var planned: int = clampi(int(params.get("seasons", req_years * spy)), 1, max_y * spy)
	s._bulk_begin(planned)
	_init_multi_run(
		s,
		"closed_door",
		planned,
		0,
		bool(params.get("lifespan_warn_acknowledged", false)),
		{
			"years": req_years,
			"start_age": s.player.age,
			"total_tu_vi": 0.0,
			"retained_tu_vi": 0.0,
			"discarded_tu_vi": 0.0,
			"total_stages": 0,
			"suppress_bottleneck_stop": false,
		}
	)
	s._bump_state_revision()
	var intro: String = "Entering closed-door seclusion for %d year(s) (%d seasons)." % [req_years, planned]
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "closed_door",
		"years": req_years,
		"planned_seasons": planned,
		"elapsed_seasons": 0,
		"seasons_spent": 0,
		"total_tu_vi": 0.0,
		"retained_tu_vi": 0.0,
		"discarded_tu_vi": 0.0,
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"events": [],
		"lines": [intro],
	}


static func _multi_step_closed_door(s: Object, opts: Dictionary) -> Dictionary:
	if bool(s._multi_run.get("paused", false)):
		return _multi_fail(
			"multi_paused",
			"stepped seclusion is paused; call multi_continue() or multi_end()",
			["Stepped seclusion is paused; continue or end first."],
			{
				"done": false,
				"paused": true,
				"stop_reason": str(s._multi_run.get("stop_reason", "")),
				"done_reason": str(s._multi_run.get("done_reason", ""))
			}
		)
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _multi_fail(
			"look_only_lock",
			str(blk.get("kind", "event")),
			[str(blk.get("reason", "Locked while a blocking decision is waiting."))],
			{"done": false, "paused": true, "stop_reason": "blocking_event", "done_reason": ""}
		)
	if bool(opts.get("player_stop", false)):
		s._multi_stop_latched = true

	var ev_start: int = s._events.size()
	var realm_before: int = s.player.realm_index
	var elapsed_before: int = int(s._multi_run.get("elapsed_seasons", 0))
	var planned_now: int = maxi(1, int(s._multi_run.get("planned_seasons", elapsed_before + 1)))
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))

	# Codex #11: check upkeep_shortfall BEFORE the first bill (e.g. rent) would evict/degrade.
	if elapsed_before == 0:
		var pre_upk: Dictionary = _check_pre_bill_upkeep_shortfall(s, opts)
		if str(pre_upk.get("stop_reason", "")) != "":
			s._multi_run["paused"] = true
			s._multi_run["stop_reason"] = str(pre_upk.stop_reason)
			s.sync_player()
			s._bump_state_revision()
			return _closed_door_step_result(
				s, ev_start, false, true, str(pre_upk.stop_reason), "", 0, planned_now, start_age,
				0.0, 0, 0, {}, ["Seclusion paused (%s) before first upkeep bill." % str(pre_upk.stop_reason)],
				pre_upk, true, 0.0, 0.0
			)

	var p: Dictionary = s._pass_season("closed_door", -1.0, elapsed_before == 0)
	var elapsed_now: int = elapsed_before + 1
	var raw_tv: float = float(p.get("tu_vi", 0.0))
	var ret_tv: float = float(p.get("retained_tu_vi", raw_tv))
	var disc_tv: float = float(p.get("discarded_tu_vi", maxf(0.0, raw_tv - ret_tv)))
	var total_tu_vi: float = float(s._multi_run.get("total_tu_vi", 0.0)) + raw_tv
	var retained_tu_vi: float = float(s._multi_run.get("retained_tu_vi", 0.0)) + ret_tv
	var discarded_tu_vi: float = float(s._multi_run.get("discarded_tu_vi", 0.0)) + disc_tv
	var total_stages: int = int(s._multi_run.get("total_stages", 0)) + int(p.get("stages", 0))
	s._multi_run["elapsed_seasons"] = elapsed_now
	s._multi_run["total_tu_vi"] = total_tu_vi
	s._multi_run["retained_tu_vi"] = retained_tu_vi
	s._multi_run["discarded_tu_vi"] = discarded_tu_vi
	s._multi_run["total_stages"] = total_stages
	_record_digest_events(s, Array(p.get("news", [])))
	var lines: Array = s._news_lines(Array(p.get("news", [])))

	if bool(p.get("died", false)) or s.life_over or not s.player.alive:
		var digest_d: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		var uniq_d: int = _unique_digest_event_count(s)
		s._multi_run = {}
		s._multi_stop_latched = false
		s._bulk_end()
		lines.push_front(_closed_door_summary_line(s, elapsed_now, retained_tu_vi, total_stages))
		lines.append_array(s.death_lines())
		return _closed_door_step_result(
			s, ev_start, true, false, "death", "death", elapsed_now, planned_now, start_age,
			total_tu_vi, total_stages, 1, digest_d, lines, {"unique_world_events": uniq_d}, true, retained_tu_vi, discarded_tu_vi
		)

	lines.append_array(_drain_seclusion_wakeups(s, opts))
	var bchk: Dictionary = _evaluate_multi_boundary_stops(s, realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	var c_stops: Array = Array(p.get("closed_door_stops", []))
	if stop_reason == "" and not c_stops.is_empty():
		stop_reason = "companion_alert"
	if stop_reason != "" and elapsed_now < planned_now:
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = stop_reason
		if stop_reason == "heart_demon":
			_maybe_fire_heart_demon_intrusion(s, bchk, lines)
		var digest_p: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		lines.append("Seclusion paused (%s) after %d season(s)." % [stop_reason, elapsed_now])
		if not digest_p.is_empty():
			lines.append_array(Array(digest_p.get("lines", [])))
		s.sync_player()
		s._bump_state_revision()
		return _closed_door_step_result(
			s, ev_start, false, true, stop_reason, "", elapsed_now, planned_now, start_age,
			total_tu_vi, total_stages, 1, digest_p, lines, bchk, true, retained_tu_vi, discarded_tu_vi
		)

	if elapsed_now >= planned_now:
		var digest_done: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		var uniq_done: int = _unique_digest_event_count(s)
		bchk["unique_world_events"] = uniq_done
		maybe_trigger_post_seclusion_emergence(s, elapsed_now, lines)
		s._multi_run = {}
		s._multi_stop_latched = false
		_end_bulk_replan(s, true)
		lines.push_front(_closed_door_summary_line(s, elapsed_now, retained_tu_vi, total_stages))
		if CultivationRules.at_bottleneck(s.player, s.gd):
			lines.append(
				"  Seclusion stopped at bình cảnh (%.0f retained, %.0f discarded tu vi)."
				% [retained_tu_vi, discarded_tu_vi]
			)
		if not digest_done.is_empty():
			lines.append_array(Array(digest_done.get("lines", [])))
		s._bump_state_revision()
		return _closed_door_step_result(
			s, ev_start, true, false, "done", "completed", elapsed_now, planned_now, start_age,
			total_tu_vi, total_stages, 1, digest_done, lines, bchk, true, retained_tu_vi, discarded_tu_vi
		)

	s._bump_state_revision()
	return _closed_door_step_result(
		s, ev_start, false, false, "", "", elapsed_now, planned_now, start_age,
		total_tu_vi, total_stages, 1, {}, lines, bchk, true, retained_tu_vi, discarded_tu_vi
	)


static func _multi_continue_closed_door(s: Object) -> Dictionary:
	var elapsed_now: int = int(s._multi_run.get("elapsed_seasons", 0))
	var planned_now: int = maxi(1, int(s._multi_run.get("planned_seasons", elapsed_now)))
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))
	var total_tu_vi: float = float(s._multi_run.get("total_tu_vi", 0.0))
	var retained_tu_vi: float = float(s._multi_run.get("retained_tu_vi", total_tu_vi))
	var discarded_tu_vi: float = float(s._multi_run.get("discarded_tu_vi", 0.0))
	var total_stages: int = int(s._multi_run.get("total_stages", 0))
	if elapsed_now >= planned_now:
		var digest_done: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		var uniq_done_c: int = _unique_digest_event_count(s)
		var done_lines: Array = [_closed_door_summary_line(s, elapsed_now, retained_tu_vi, total_stages)]
		maybe_trigger_post_seclusion_emergence(s, elapsed_now, done_lines)
		s._multi_run = {}
		s._multi_stop_latched = false
		_end_bulk_replan(s, true)
		s._bump_state_revision()
		if not digest_done.is_empty():
			done_lines.append_array(Array(digest_done.get("lines", [])))
		return _closed_door_step_result(
			s, -1, true, false, "done", "completed", elapsed_now, planned_now, start_age,
			total_tu_vi, total_stages, 0, digest_done, done_lines, {"unique_world_events": uniq_done_c}, false, retained_tu_vi, discarded_tu_vi
		)
	s._multi_run["paused"] = false
	s._multi_run["stop_reason"] = ""
	s._multi_run["done_reason"] = ""
	s._multi_stop_latched = false
	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "closed_door",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": elapsed_now,
		"seasons_elapsed": elapsed_now,
		"planned_seasons": planned_now,
		"seasons_spent": 0,
		"total_tu_vi": total_tu_vi,
		"retained_tu_vi": retained_tu_vi,
		"discarded_tu_vi": discarded_tu_vi,
		"events": [],
		"lines": ["Resumed closed-door seclusion (%d/%d seasons)." % [elapsed_now, planned_now]],
	}


# --- Stepped Retreat Until Ripe (time-and-turn.md Rule 8, AC-TT-28) -----------------


static func _virtual_herb_pool_snapshot(s: Object, sh: StatSheet) -> Array:
	var pool: Array = []
	if s.db == null or s.player == null or s.gd == null:
		return pool
	var spy: float = float(maxi(1, int(s.gd.cultivation_rules().seasons_per_year)))
	var h: float = maxf(0.0, CharacterRules.herb_growth(s.player, s.gd, sh).total)
	var home_place: Dictionary = s.db.get_record("places", s.player.home_id) if s.player.home_id != "" else {}
	var max_plots: int = s.field.plot_count(s.player, sh) if s.field != null else 0
	var has_sg: bool = h > 0.0 and BeastKeeper.has_spirit_garden(s.player, s.gd, sh, s.tree)
	var has_cap12: bool = s.player.has_capability(12)
	var cap12_rate: float = maxf(0.0, float(s.gd.capability(12).params.rate)) if has_cap12 else 0.0
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) != "herb":
			continue
		var tpl: String = str(it.get("template", ""))
		var hdef: Dictionary = s.gd.herb(tpl)
		var p_idx: int = int(it.get("plot", -1))
		var delta_s: float = 0.0
		var sg_bonus: float = 0.0
		var source: String = "bag"
		if p_idx >= 0 and p_idx < max_plots:
			var fg: float = maxf(0.0, float(HerbFit.fit(s.gd, hdef, home_place).growth))
			delta_s = (1.0 / spy) * h * fg
			if has_sg and fg > 0.0 and not bool(it.get("spirit_garden_applied", false)):
				sg_bonus = delta_s
			source = "plot"
		elif p_idx >= max_plots:
			source = "frozen"
		elif has_cap12:
			delta_s = (1.0 / spy) * h * cap12_rate
			source = "cap12_bag"
		var els: Array = ItemFactory.herb_elements(hdef) if not hdef.is_empty() else []
		(
			pool
			. append(
				{
					"id": str(it.get("id", "")),
					"template": tpl,
					"name": str(it.get("name", hdef.get("name", tpl))),
					"age": float(it.get("age", 0.0)),
					"plot": p_idx,
					"source": source,
					"delta_s": delta_s,
					"sg_bonus": sg_bonus,
					"elements": els,
					"el_count": els.size(),
				}
			)
		)
	return pool


static func _virtual_pool_satisfies(gd: GameData, recipe: Dictionary, pool: Array) -> Dictionary:
	var used: Dictionary = {}
	var chosen: Array = []
	var missing: Array = []
	var ings: Array = Array(recipe.get("ingredients", []))
	var sorted_pool: Array = pool.duplicate()
	sorted_pool.sort_custom(
		func(a, b):
			return (
				float(a.age) < float(b.age)
				if not is_equal_approx(float(a.age), float(b.age))
				else str(a.id) < str(b.id)
			)
	)
	for ing in ings:
		if not Alchemy.is_herb_entry(ing):
			continue
		var want_tpl: String = str(ing.herb)
		var min_a: float = float(ing.min_age)
		var qty: int = int(ing.qty)
		var got: int = 0
		for item in sorted_pool:
			if got >= qty:
				break
			if not used.has(item.id) and str(item.template) == want_tpl and float(item.age) >= min_a - 1e-9:
				used[item.id] = true
				chosen.append(item.id)
				got += 1
		if got < qty:
			missing.append("%s >= %.0f năm: %d of %d" % [str(gd.herb(want_tpl).get("name", want_tpl)), min_a, got, qty])
	for ing in ings:
		if Alchemy.is_herb_entry(ing):
			continue
		var el: String = str(ing.element)
		var need: float = float(ing.value)
		var cands: Array = []
		for item in sorted_pool:
			if (
				used.has(item.id)
				or _PlantPlan.is_main_herb_of(recipe, str(item.template))
				or not (item.elements as Array).has(el)
			):
				continue
			var v: float = Alchemy.value_at(gd, str(item.template), float(item.age))
			if v > 0.0:
				cands.append({"id": item.id, "el_count": int(item.el_count), "value": v, "age": float(item.age)})
		cands.sort_custom(
			func(a, b):
				if int(a.el_count) != int(b.el_count):
					return int(a.el_count) < int(b.el_count)
				if not is_equal_approx(float(a.value), float(b.value)):
					return float(a.value) > float(b.value)
				return str(a.id) < str(b.id)
		)
		var acc: float = 0.0
		for cand in cands:
			if acc >= need - 1e-9:
				break
			used[cand.id] = true
			chosen.append(cand.id)
			acc += float(cand.value)
		if acc < need - 1e-9:
			missing.append("%s %.0f needed, %.0f held" % [gd.element_name(el), need, acc])
	return {"ok": missing.is_empty(), "items": chosen, "missing": missing}


## Pure read-only or pre-begin feasibility analysis for `retreat_until_ripe`.
static func analyze_retreat_until_ripe(s: Object, recipe_id: String, is_preview: bool) -> Dictionary:
	var fail := func(code: String, msg: String, missing: Array = []) -> Dictionary:
		return _multi_fail(code, code, [msg], {"missing": missing})
	if s.db == null or s.player == null or s.gd == null:
		return fail.call("no_game", "No game in progress.")
	if not is_preview:
		var g: Dictionary = s._guard(true)
		if not bool(g.ok):
			return fail.call(s._guard_reason(g), str(Array(g.get("lines", ["Cannot retreat now."]))[0]))
		if not s._multi_run.is_empty() or s.player.sealing_job != null:
			return fail.call("multi_already_active", "A multi-season job is already in progress.")

	var recipe: Dictionary = {}
	if recipe_id == "":
		if CultivationRules.is_capped(s.player, s.gd) or s.player.realm_index >= s.gd.realms().size() - 1:
			return (
				fail
				. call(
					"at_max_realm",
					"You are already at the highest realm; pass an explicit recipe id to retreat for a non-breakthrough pill."
				)
			)
		recipe = _PlantPlan.recipe_for_tag(s.gd, str(s.gd.realm(s.player.realm_index + 1).entry_requirement.item_tag))
		if recipe.is_empty():
			return fail.call("unknown_recipe", "No breakthrough pill recipe found for the next realm.")
	else:
		recipe = s.gd.recipe(recipe_id)
		if recipe.is_empty():
			return fail.call("unknown_recipe", "Unknown recipe '%s'." % recipe_id)
	var v_loc: Dictionary = validate_retreat_entry(s, {"allow_at_bottleneck": true, "is_preview": true})
	if not bool(v_loc.ok):
		return fail.call(str(v_loc.code), str(Array(v_loc.get("lines", ["Cannot retreat now."]))[0]))

	var missing_prereqs: Array = []
	if s.player.skill_level(Alchemy.SKILL) + 1 < int(recipe.get("min_level", 1)):
		missing_prereqs.append(
			"Đan Đạo level %d required (you have %d)" % [int(recipe.min_level), s.player.skill_level(Alchemy.SKILL)]
		)
	var fuel_lt: int = s.alchemy.fuel(recipe) if s.alchemy != null else 0
	if fuel_lt > s.player.linh_thach:
		missing_prereqs.append("Cauldron fuel requires %d LT (you have %d)" % [fuel_lt, s.player.linh_thach])
	if not missing_prereqs.is_empty():
		return fail.call(
			"missing_non_growing_prereq",
			"Missing prerequisites: %s." % "; ".join(PackedStringArray(missing_prereqs)),
			missing_prereqs
		)

	var sh: StatSheet = s.sheet()
	var pool: Array = _virtual_herb_pool_snapshot(s, sh)
	if bool(_virtual_pool_satisfies(s.gd, recipe, pool).ok):
		return fail.call(
			"already_ripe",
			"Herbs for %s are already ripe in your field and inventory." % str(recipe.get("name", recipe.id))
		)
	if maxf(0.0, CharacterRules.herb_growth(s.player, s.gd, sh).total) <= 0.0:
		return fail.call("zero_herb_growth", "No herb can ripen at current growth (h = 0).")

	var ings: Array = Array(recipe.get("ingredients", []))
	var batch_slots: Array = []
	var batch_item_ids: Array = []
	var batch_min_ages: Dictionary = {}
	var zero_fit_blocked: bool = false
	var reserved_check: Dictionary = {}

	for ing in ings:
		if not Alchemy.is_herb_entry(ing):
			continue
		var want_tpl: String = str(ing.herb)
		var min_a: float = float(ing.min_age)
		var qty: int = int(ing.qty)
		var n_qual_now: int = 0
		var aging_items: Array = []
		var n_stalled: int = 0
		for item in pool:
			if str(item.template) != want_tpl:
				continue
			if float(item.age) >= min_a - 1e-9:
				n_qual_now += 1
				reserved_check[item.id] = true
			elif float(item.delta_s) > 0.0:
				aging_items.append(item)
				reserved_check[item.id] = true
			elif int(item.plot) >= 0:
				n_stalled += 1
		if n_qual_now < qty:
			if aging_items.is_empty():
				if n_stalled > 0:
					zero_fit_blocked = true
				else:
					missing_prereqs.append(
						(
							"No aging %s planted (need %d >= %.0fy, have %d ripe)"
							% [str(s.gd.herb(want_tpl).get("name", want_tpl)), qty, min_a, n_qual_now]
						)
					)
			elif n_qual_now + aging_items.size() < qty:
				batch_slots.append(
					{
						"herb": want_tpl,
						"name": str(s.gd.herb(want_tpl).get("name", want_tpl)),
						"min_age": min_a,
						"qty": qty,
						"n_qual_now": n_qual_now,
						"n_aging": aging_items.size()
					}
				)
				for ai in aging_items:
					if not batch_item_ids.has(str(ai.id)):
						batch_item_ids.append(str(ai.id))
					batch_min_ages[str(ai.id)] = maxf(float(batch_min_ages.get(str(ai.id), 0.0)), min_a)

	for ing in ings:
		if Alchemy.is_herb_entry(ing):
			continue
		var el: String = str(ing.element)
		var need_v: float = float(ing.value)
		var cur_v: float = 0.0
		var has_aging_c: bool = false
		var has_stalled_c: bool = false
		for item in pool:
			if (
				reserved_check.has(item.id)
				or _PlantPlan.is_main_herb_of(recipe, str(item.template))
				or not (item.elements as Array).has(el)
			):
				continue
			cur_v += Alchemy.value_at(s.gd, str(item.template), float(item.age))
			if float(item.delta_s) > 0.0:
				has_aging_c = true
			elif int(item.plot) >= 0:
				has_stalled_c = true
		if cur_v < need_v - 1e-9 and not has_aging_c:
			if has_stalled_c:
				zero_fit_blocked = true
			else:
				missing_prereqs.append(
					"No aging %s companion herb planted (need %.0f, have %.0f)" % [s.gd.element_name(el), need_v, cur_v]
				)

	if not missing_prereqs.is_empty():
		return fail.call(
			"missing_non_growing_prereq",
			"Missing growing herbs: %s." % "; ".join(PackedStringArray(missing_prereqs)),
			missing_prereqs
		)
	if zero_fit_blocked:
		return fail.call(
			"zero_herb_growth", "Planted target herbs have zero growth rate at this home (fit_growth <= 0)."
		)

	var target_mode: String = "batch_ripe" if not batch_slots.is_empty() else "recipe_ripe"
	var sim_pool: Array = pool.duplicate(true)
	var proj_k: int = 0
	while proj_k < 4000:
		proj_k += 1
		for item in sim_pool:
			if float(item.delta_s) > 0.0:
				item["age"] = (
					float(item.age) + float(item.delta_s) + (float(item.get("sg_bonus", 0.0)) if proj_k == 1 else 0.0)
				)
		if target_mode == "batch_ripe":
			var all_ripe: bool = true
			for bid in batch_item_ids:
				var found_b: bool = false
				for item in sim_pool:
					if str(item.id) == str(bid):
						found_b = true
						if float(item.age) < float(batch_min_ages[bid]) - 1e-9:
							all_ripe = false
						break
				if not found_b or not all_ripe:
					all_ripe = false
					break
			if all_ripe:
				break
		elif bool(_virtual_pool_satisfies(s.gd, recipe, sim_pool).ok):
			break

	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var max_y: int = maxi(1, int(s.gd.session().closed_door.max_years))
	var cap_seasons: int = max_y * spy
	var inv_seasons: int = mini(proj_k, cap_seasons)
	var cap7_mult: float = (
		clampf(float(s.gd.capability(7).params.age_mult), 1e-6, 1.0) if s.player.has_capability(7) else 1.0
	)
	var inv_life_years: float = (
		(1.0 + float(maxi(0, inv_seasons - 1)) * cap7_mult) / float(spy) if inv_seasons >= 1 else 0.0
	)
	var total_life_years: float = (1.0 + float(maxi(0, proj_k - 1)) * cap7_mult) / float(spy) if proj_k >= 1 else 0.0
	var l_cap: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh).total)
	var fatal_year: int = (
		(s.year + int(ceil(maxf(0.0, l_cap - s.player.age)))) if (s.player.age + total_life_years >= l_cap) else -1
	)
	var ripe_herbs_preview: Array = []
	for item in sim_pool:
		if float(item.delta_s) > 0.0:
			ripe_herbs_preview.append(
				{
					"id": str(item.id),
					"template": str(item.template),
					"name": str(item.name),
					"plot": int(item.plot),
					"source": str(item.source),
					"projected_age": float(item.age)
				}
			)
	var chunk_note: String = (
		(
			"Runs up to %d seasons (%d years) per stretch; Continue resumes without re-triggering Season-1 warm-up."
			% [cap_seasons, max_y]
		)
		if proj_k > cap_seasons
		else ""
	)
	var batch_note: String = ""
	if target_mode == "batch_ripe" and not batch_slots.is_empty():
		var bs: Dictionary = batch_slots[0]
		batch_note = (
			"%d/%d %s ripe in %d seasons — harvest & replant final wave."
			% [int(bs.n_qual_now) + int(bs.n_aging), int(bs.qty), str(bs.name), proj_k]
		)

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"recipe_id": str(recipe.id),
		"recipe_name": str(recipe.get("name", recipe.id)),
		"target_mode": target_mode,
		"projected_seasons_total": proj_k,
		"invocation_seasons": inv_seasons,
		"cap_seasons": cap_seasons,
		"seasons": inv_seasons,
		"lifespan_years": inv_life_years,
		"total_lifespan_years": total_life_years,
		"age_end": s.player.age + inv_life_years,
		"fatal_year": fatal_year,
		"risk_band": "can_kill" if fatal_year >= 0 else "none",
		"can_kill": fatal_year >= 0,
		"ripe_herbs": ripe_herbs_preview,
		"batch_slots": batch_slots,
		"batch_item_ids": batch_item_ids,
		"batch_min_ages": batch_min_ages,
		"batch_note": batch_note,
		"chunk_note": chunk_note,
		"stops":
		["death", "blocking_event", "fight", "breakthrough", "lifespan_warning", "health_below_half", "player_stop"],
		"lines": [],
	}


static func _multi_begin_retreat_until_ripe(s: Object, params: Dictionary) -> Dictionary:
	var analysis: Dictionary = analyze_retreat_until_ripe(s, str(params.get("recipe_id", "")), false)
	if not bool(analysis.ok):
		return analysis
	var inv_seasons: int = int(analysis.invocation_seasons)
	var proj_total: int = int(analysis.projected_seasons_total)
	var cap_seasons: int = int(analysis.cap_seasons)
	s._bulk_begin(inv_seasons)
	_init_multi_run(
		s,
		"retreat_until_ripe",
		inv_seasons,
		0,
		bool(params.get("lifespan_warn_acknowledged", false)),
		{
			"recipe_id": str(analysis.recipe_id),
			"recipe_name": str(analysis.recipe_name),
			"target_mode": str(analysis.target_mode),
			"batch_item_ids": Array(analysis.batch_item_ids).duplicate(),
			"batch_min_ages": Dictionary(analysis.batch_min_ages).duplicate(true),
			"projected_seasons_total": proj_total,
			"cap_seasons": cap_seasons,
			"chunk_elapsed": 0,
			"start_age": s.player.age,
			"suppress_bottleneck_stop": true,
		}
	)
	s._bump_state_revision()
	var intro: String = (
		"Entering closed-door retreat until %s is ripe (%d season(s) projected%s)."
		% [str(analysis.recipe_name), proj_total, ("; chunk cap %d" % cap_seasons) if proj_total > cap_seasons else ""]
	)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"kind": "retreat_until_ripe",
		"recipe_id": str(analysis.recipe_id),
		"target_mode": str(analysis.target_mode),
		"planned_seasons": inv_seasons,
		"projected_seasons_total": proj_total,
		"invocation_seasons": inv_seasons,
		"elapsed_seasons": 0,
		"seasons_spent": 0,
		"preview": analysis.duplicate(true),
		"events": [],
		"lines": [intro],
	}


static func _check_retreat_ripe_status(s: Object) -> Dictionary:
	var recipe: Dictionary = s.gd.recipe(str(s._multi_run.get("recipe_id", "")))
	if recipe.is_empty():
		return {"done_reason": "", "ripe_herbs": []}
	var pool: Array = _virtual_herb_pool_snapshot(s, s.sheet())
	var sat: Dictionary = _virtual_pool_satisfies(s.gd, recipe, pool)
	if bool(sat.ok):
		var chosen_set: Dictionary = {}
		for cid in Array(sat.items):
			chosen_set[str(cid)] = true
		var ripe_h: Array = []
		for item in pool:
			if chosen_set.has(str(item.id)):
				ripe_h.append(
					{
						"id": str(item.id),
						"template": str(item.template),
						"name": str(item.name),
						"plot": int(item.plot),
						"age": float(item.age),
						"source": str(item.source)
					}
				)
		return {"done_reason": "recipe_ripe", "ripe_herbs": ripe_h}
	if str(s._multi_run.get("target_mode", "")) == "batch_ripe":
		var bids: Array = Array(s._multi_run.get("batch_item_ids", []))
		var bmins: Dictionary = Dictionary(s._multi_run.get("batch_min_ages", {}))
		if not bids.is_empty():
			var all_ripe: bool = true
			var ripe_h: Array = []
			for bid in bids:
				var it_rec: Dictionary = s.db.get_record("items", str(bid))
				if it_rec.is_empty() or str(it_rec.get("owner_id", "")) != s.player.id:
					continue
				var age_v: float = float(it_rec.get("age", 0.0))
				if age_v < float(bmins.get(str(bid), 0.0)) - 1e-9:
					all_ripe = false
					break
				ripe_h.append(
					{
						"id": str(bid),
						"template": str(it_rec.get("template", "")),
						"name": str(it_rec.get("name", "")),
						"plot": int(it_rec.get("plot", -1)),
						"age": age_v
					}
				)
			if all_ripe and not ripe_h.is_empty():
				return {"done_reason": "batch_ripe", "ripe_herbs": ripe_h}
	return {"done_reason": "", "ripe_herbs": []}


static func _multi_step_retreat_until_ripe(s: Object, opts: Dictionary) -> Dictionary:
	if bool(s._multi_run.get("paused", false)):
		return _multi_fail(
			"multi_paused",
			"stepped retreat is paused; call multi_continue() or multi_end()",
			["Stepped retreat is paused; continue or end first."],
			{
				"done": false,
				"paused": true,
				"stop_reason": str(s._multi_run.get("stop_reason", "")),
				"done_reason": str(s._multi_run.get("done_reason", ""))
			}
		)
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return _multi_fail(
			"look_only_lock",
			str(blk.get("kind", "event")),
			[str(blk.get("reason", "Locked while a blocking decision is waiting."))],
			{"done": false, "paused": true, "stop_reason": "blocking_event", "done_reason": ""}
		)
	if bool(opts.get("player_stop", false)):
		s._multi_stop_latched = true

	var ev_start: int = s._events.size()
	var realm_before: int = s.player.realm_index
	var elapsed_before: int = int(s._multi_run.get("elapsed_seasons", 0))
	var chunk_elapsed_before: int = int(s._multi_run.get("chunk_elapsed", 0))
	var cap_seasons: int = int(s._multi_run.get("cap_seasons", 200))
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))
	var planned_now: int = int(s._multi_run.get("planned_seasons", elapsed_before + 1))
	var rid_now: String = str(s._multi_run.get("recipe_id", ""))

	# Codex #11: check upkeep_shortfall BEFORE the first bill (e.g. rent) would evict/degrade.
	if elapsed_before == 0:
		var pre_upk: Dictionary = _check_pre_bill_upkeep_shortfall(s, opts)
		if str(pre_upk.get("stop_reason", "")) != "":
			s._multi_run["paused"] = true
			s._multi_run["stop_reason"] = str(pre_upk.stop_reason)
			s.sync_player()
			s._bump_state_revision()
			return _retreat_step_result(
				s,
				ev_start,
				false,
				true,
				str(pre_upk.stop_reason),
				"",
				0,
				planned_now,
				start_age,
				rid_now,
				0,
				[],
				{},
				["Retreat paused (%s) before first upkeep bill." % str(pre_upk.stop_reason)],
				pre_upk
			)

	if s.ratings_on() and s._bulk_left <= 1 and chunk_elapsed_before < cap_seasons:
		s._bulk_overshoot = true

	var p: Dictionary = s._pass_season("closed_door", -1.0, elapsed_before == 0)
	var elapsed_now: int = elapsed_before + 1
	var chunk_elapsed_now: int = chunk_elapsed_before + 1
	var raw_tv: float = float(p.get("tu_vi", 0.0))
	var ret_tv: float = float(p.get("retained_tu_vi", raw_tv))
	var disc_tv: float = float(p.get("discarded_tu_vi", maxf(0.0, raw_tv - ret_tv)))
	var total_tu_vi: float = float(s._multi_run.get("total_tu_vi", 0.0)) + raw_tv
	var retained_tu_vi: float = float(s._multi_run.get("retained_tu_vi", 0.0)) + ret_tv
	var discarded_tu_vi: float = float(s._multi_run.get("discarded_tu_vi", 0.0)) + disc_tv
	var total_stages: int = int(s._multi_run.get("total_stages", 0)) + int(p.get("stages", 0))
	s._multi_run["elapsed_seasons"] = elapsed_now
	s._multi_run["chunk_elapsed"] = chunk_elapsed_now
	s._multi_run["total_tu_vi"] = total_tu_vi
	s._multi_run["retained_tu_vi"] = retained_tu_vi
	s._multi_run["discarded_tu_vi"] = discarded_tu_vi
	s._multi_run["total_stages"] = total_stages
	_record_digest_events(s, Array(p.get("news", [])))
	var lines: Array = s._news_lines(Array(p.get("news", [])))
	planned_now = int(s._multi_run.get("planned_seasons", elapsed_now))
	var tv_snap := {"total_tu_vi": total_tu_vi, "retained_tu_vi": retained_tu_vi, "discarded_tu_vi": discarded_tu_vi, "total_stages": total_stages}

	if bool(p.get("died", false)) or s.life_over or not s.player.alive:
		var digest_d: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		tv_snap["unique_world_events"] = _unique_digest_event_count(s)
		s._multi_run = {}
		s._multi_stop_latched = false
		s._bulk_end()
		lines.append_array(s.death_lines())
		return _retreat_step_result(
			s,
			ev_start,
			true,
			false,
			"death",
			"death",
			elapsed_now,
			planned_now,
			start_age,
			rid_now,
			1,
			[],
			digest_d,
			lines,
			tv_snap
		)

	lines.append_array(_drain_seclusion_wakeups(s, opts))
	var bchk: Dictionary = _evaluate_multi_boundary_stops(s, realm_before, opts)
	bchk.merge(tv_snap, false)
	var stop_reason: String = str(bchk.stop_reason)
	var c_stops: Array = Array(p.get("closed_door_stops", []))
	if stop_reason == "" and not c_stops.is_empty():
		stop_reason = "companion_alert"
	if stop_reason != "":
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = stop_reason
		if stop_reason == "heart_demon":
			_maybe_fire_heart_demon_intrusion(s, bchk, lines)
		var digest_p: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		lines.append("Retreat paused (%s) after %d season(s)." % [stop_reason, elapsed_now])
		if not digest_p.is_empty():
			lines.append_array(Array(digest_p.get("lines", [])))
		s.sync_player()
		s._bump_state_revision()
		return _retreat_step_result(
			s,
			ev_start,
			false,
			true,
			stop_reason,
			"",
			elapsed_now,
			planned_now,
			start_age,
			rid_now,
			1,
			[],
			digest_p,
			lines,
			bchk
		)

	var ripe_chk: Dictionary = _check_retreat_ripe_status(s)
	var done_reason: String = str(ripe_chk.done_reason)
	if done_reason != "":
		var digest_done: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		bchk["unique_world_events"] = _unique_digest_event_count(s)
		maybe_trigger_post_seclusion_emergence(s, elapsed_now, lines)
		s._multi_run = {}
		s._multi_stop_latched = false
		_end_bulk_replan(s, true)
		lines.append(
			(
				"Retreat finished (%s) after %d season(s); herbs remain in plots ready to harvest."
				% [done_reason, elapsed_now]
			)
		)
		if not digest_done.is_empty():
			lines.append_array(Array(digest_done.get("lines", [])))
		s._bump_state_revision()
		return _retreat_step_result(
			s,
			ev_start,
			true,
			false,
			"done",
			done_reason,
			elapsed_now,
			planned_now,
			start_age,
			rid_now,
			1,
			Array(ripe_chk.ripe_herbs).duplicate(true),
			digest_done,
			lines,
			bchk
		)

	if chunk_elapsed_now >= cap_seasons:
		var digest_cap: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = "done"
		s._multi_run["done_reason"] = "cap_reached"
		_end_bulk_replan(s, true)
		lines.append("Seclusion chunk cap reached (%d seasons); press Continue to resume waiting." % cap_seasons)
		if not digest_cap.is_empty():
			lines.append_array(Array(digest_cap.get("lines", [])))
		s._bump_state_revision()
		return _retreat_step_result(
			s,
			ev_start,
			false,
			true,
			"done",
			"cap_reached",
			elapsed_now,
			planned_now,
			start_age,
			rid_now,
			1,
			[],
			digest_cap,
			lines,
			bchk
		)

	s._bump_state_revision()
	return _retreat_step_result(
		s, ev_start, false, false, "", "", elapsed_now, planned_now, start_age, rid_now, 1, [], {}, lines, bchk
	)


static func _multi_continue_retreat_until_ripe(s: Object) -> Dictionary:
	var rid: String = str(s._multi_run.get("recipe_id", ""))
	var elapsed_now: int = int(s._multi_run.get("elapsed_seasons", 0))
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))
	var planned_now: int = int(s._multi_run.get("planned_seasons", elapsed_now))
	var total_tu_vi: float = float(s._multi_run.get("total_tu_vi", 0.0))
	var retained_tu_vi: float = float(s._multi_run.get("retained_tu_vi", total_tu_vi))
	var discarded_tu_vi: float = float(s._multi_run.get("discarded_tu_vi", 0.0))
	var tv_snap := {
		"total_tu_vi": total_tu_vi,
		"retained_tu_vi": retained_tu_vi,
		"discarded_tu_vi": discarded_tu_vi,
		"total_stages": int(s._multi_run.get("total_stages", 0)),
	}
	var ripe_chk: Dictionary = _check_retreat_ripe_status(s)
	if str(ripe_chk.done_reason) != "":
		var digest_done: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		tv_snap["unique_world_events"] = _unique_digest_event_count(s)
		var done_lines_r: Array = ["Herbs are already ripe (%s)." % str(ripe_chk.done_reason)]
		maybe_trigger_post_seclusion_emergence(s, elapsed_now, done_lines_r)
		s._multi_run = {}
		s._multi_stop_latched = false
		_end_bulk_replan(s, true)
		s._bump_state_revision()
		return _retreat_step_result(
			s,
			-1,
			true,
			false,
			"done",
			str(ripe_chk.done_reason),
			elapsed_now,
			planned_now,
			start_age,
			rid,
			0,
			Array(ripe_chk.ripe_herbs).duplicate(true),
			digest_done,
			done_lines_r,
			tv_snap,
			false
		)

	var cap_seasons: int = int(s._multi_run.get("cap_seasons", 200))
	if str(s._multi_run.get("done_reason", "")) == "cap_reached":
		var rem_preview: Dictionary = analyze_retreat_until_ripe(s, rid, true)
		var next_chunk: int = maxi(
			1,
			(
				mini(int(rem_preview.get("projected_seasons_total", cap_seasons)), cap_seasons)
				if bool(rem_preview.get("ok", false))
				else cap_seasons
			)
		)
		s._bulk_begin(next_chunk)
		s._multi_run["chunk_elapsed"] = 0
		s._multi_run["planned_seasons"] = elapsed_now + next_chunk
		s._multi_run["digest_event_ids"] = []
	elif int(s._multi_run.get("chunk_elapsed", 0)) >= cap_seasons:
		var digest_cap: Dictionary = _compile_unemitted_seclusion_digest(s) if elapsed_now >= 2 else {}
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = "done"
		s._multi_run["done_reason"] = "cap_reached"
		_end_bulk_replan(s, true)
		s._bump_state_revision()
		return _retreat_step_result(
			s,
			-1,
			false,
			true,
			"done",
			"cap_reached",
			elapsed_now,
			planned_now,
			start_age,
			rid,
			0,
			[],
			digest_cap,
			["Seclusion chunk cap reached (%d seasons); press Continue to resume waiting." % cap_seasons],
			{},
			false
		)

	s._multi_run["paused"] = false
	s._multi_run["stop_reason"] = ""
	s._multi_run["done_reason"] = ""
	s._multi_stop_latched = false
	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": elapsed_now,
		"seasons_elapsed": elapsed_now,
		"planned_seasons": int(s._multi_run.get("planned_seasons", elapsed_now)),
		"seasons_spent": 0,
		"total_tu_vi": total_tu_vi,
		"retained_tu_vi": retained_tu_vi,
		"discarded_tu_vi": discarded_tu_vi,
		"ripe_recipe_id": rid,
		"events": [],
		"lines": ["Resumed retreat until %s is ripe." % str(s._multi_run.get("recipe_name", rid))],
	}


static func _record_digest_events(s: Object, new_ids: Array) -> void:
	var digest_ids: Array = Array(s._multi_run.get("digest_event_ids", []))
	var all_unique: Dictionary = Dictionary(s._multi_run.get("digest_all_unique_ids", {}))
	for raw_eid in new_ids:
		var eid: String = str(raw_eid)
		if eid == "":
			continue
		digest_ids.append(eid)
		all_unique[eid] = true
	s._multi_run["digest_event_ids"] = digest_ids
	s._multi_run["digest_all_unique_ids"] = all_unique


static func _unique_digest_event_count(s: Object) -> int:
	if s._multi_run.is_empty():
		return 0
	var all_unique: Dictionary = Dictionary(s._multi_run.get("digest_all_unique_ids", {}))
	for raw_eid in Array(s._multi_run.get("digest_event_ids", [])):
		var eid: String = str(raw_eid)
		if eid != "":
			all_unique[eid] = true
	return all_unique.size()


static func _build_completion_summary(
	tu_vi_gained: float,
	tu_vi_overflow: float,
	stages_gained: int,
	unique_world_events: int,
	elapsed_seasons: int = 0
) -> Dictionary:
	return {
		"tu_vi_gained": tu_vi_gained,
		"tu_vi_overflow": tu_vi_overflow,
		"stages_gained": stages_gained,
		"unique_world_events": unique_world_events,
		"elapsed_seasons": elapsed_seasons,
	}


static func _maybe_fire_heart_demon_intrusion(s: Object, bchk: Dictionary, lines: Array) -> void:
	var hd_thr: float = heart_demon_wake_threshold(s.gd)
	var detail: Dictionary = Dictionary(bchk.get("wake_detail", {})).duplicate(true)
	detail["tam_ma"] = float(s.player.tam_ma)
	detail["threshold"] = float(detail.get("threshold", hd_thr))
	detail["recommended_action"] = "meditate_heart_demon"
	detail["text_key"] = "ui.seclusion.wake_heart_demon"
	detail["params"] = {
		"tam_ma": int(roundf(float(s.player.tam_ma))),
		"threshold": int(roundf(float(detail["threshold"]))),
	}
	var intr_line: String = (
		"A whisper of Heart Demon (Tâm Ma %.0f) fractures your stillness; pause to settle your mind (Tĩnh Tâm Điều Tức)."
		% float(s.player.tam_ma)
	)
	lines.append(intr_line)
	s._events.append(
		{
			"kind": "heart_demon_intrusion",
			"tam_ma": float(s.player.tam_ma),
			"threshold": float(detail["threshold"]),
			"recommended_action": "meditate_heart_demon",
			"text_key": "ui.seclusion.wake_heart_demon",
			"params": Dictionary(detail["params"]).duplicate(true),
		}
	)
	detail["desc"] = intr_line
	detail["intrusion_fired"] = true
	detail["hook_fired"] = false
	bchk["wake_detail"] = detail


## Compiles only WorldDB event IDs not yet emitted in an earlier pause digest during this retreat
## (`T1-05`, `T2-07`, `Codex P2-06`), marking emitted IDs so pause/resume never duplicates chronicle lines.
static func _compile_unemitted_seclusion_digest(s: Object, max_lines: int = 12) -> Dictionary:
	var emitted: Dictionary = Dictionary(s._multi_run.get("digest_emitted_ids", {}))
	var all_unique: Dictionary = Dictionary(s._multi_run.get("digest_all_unique_ids", {}))
	var raw_ids: Array = Array(s._multi_run.get("digest_event_ids", []))
	var fresh_ids: Array = []
	var seen_fresh: Dictionary = {}
	for raw_eid in raw_ids:
		var eid: String = str(raw_eid)
		if eid == "":
			continue
		all_unique[eid] = true
		if emitted.has(eid) or seen_fresh.has(eid):
			continue
		seen_fresh[eid] = true
		fresh_ids.append(eid)
	s._multi_run["digest_all_unique_ids"] = all_unique
	if fresh_ids.is_empty():
		return {
			"totals": {"deaths": 0, "breakthroughs": 0, "successions": 0, "wars": 0, "territory_transfers": 0},
			"lines": [],
			"total_events": 0,
			"truncated_count": 0,
			"emitted_event_ids": [],
		}
	var out: Dictionary = _compile_seclusion_digest(s, fresh_ids, max_lines)
	for eid in fresh_ids:
		emitted[str(eid)] = true
	s._multi_run["digest_emitted_ids"] = emitted
	return out


## Compiles a read-only grouped seclusion digest from logged WorldDB event IDs (living-world-tick.md Rule 17,
## time-and-turn.md Rule 7): totals by category, then lines grouped by known person (newest first),
## capped at `digest_lines_max = 12` with `"and N more in the log"`. Adds 0 events.
static func _compile_seclusion_digest(s: Object, event_ids: Array, max_lines: int = 12) -> Dictionary:
	var totals := {"deaths": 0, "breakthroughs": 0, "successions": 0, "wars": 0, "territory_transfers": 0}
	if s.db == null or s.player == null:
		return {"totals": totals, "lines": [], "total_events": 0, "truncated_count": 0, "emitted_event_ids": []}
	var known_ids: Dictionary = {s.player.id: true}
	for t in s.db.ties_of(s.player.id):
		var other: String = str(t.b) if str(t.a) == s.player.id else str(t.a)
		if other != "":
			known_ids[other] = true
	for mid in s.player.met_list:
		known_ids[str(mid)] = true

	var relevant: Array = []
	var seen_eids: Dictionary = {}
	for raw_eid in event_ids:
		var eid: String = str(raw_eid)
		if eid == "" or seen_eids.has(eid):
			continue
		seen_eids[eid] = true
		var ev: Dictionary = s.db.get_record("events", eid)
		if ev.is_empty():
			continue
		var known_person: String = ""
		for pid in Array(ev.get("people", [])):
			if known_ids.has(str(pid)) and str(pid) != s.player.id:
				known_person = str(pid)
				break
		var etype: String = str(ev.get("type", ""))
		var is_news: bool = (
			bool(ev.get("news", false))
			or (
				etype
				in [
					"npc_death",
					"old_age_death",
					"tick_duel_kill",
					"npc_breakthrough",
					"breakthrough",
					"sect_succession",
					"sect_war",
					"war",
					"territory_transfer",
					"place_holder_changed",
				]
			)
		)
		if known_person == "" and not is_news:
			continue
		if etype.contains("death") or etype.contains("kill"):
			totals["deaths"] += 1
		elif etype.contains("breakthrough"):
			totals["breakthroughs"] += 1
		elif etype.contains("succession"):
			totals["successions"] += 1
		elif etype.contains("war"):
			totals["wars"] += 1
		elif etype.contains("territory") or etype.contains("holder") or etype.contains("conquest"):
			totals["territory_transfers"] += 1
		relevant.append(
			{
				"id": eid,
				"year": int(ev.get("year", s.year)),
				"season": int(ev.get("season", s.season)),
				"person": known_person,
				"text": str(ev.get("text", etype)),
				"idx": relevant.size()
			}
		)

	relevant.sort_custom(
		func(a, b):
			var ka: int = 0 if str(a.person) != "" else 1
			var kb: int = 0 if str(b.person) != "" else 1
			if ka != kb:
				return ka < kb
			if str(a.person) != str(b.person):
				return str(a.person) < str(b.person)
			if int(a.year) != int(b.year):
				return int(a.year) > int(b.year)
			if int(a.season) != int(b.season):
				return int(a.season) > int(b.season)
			return int(a.idx) > int(b.idx)
	)

	var lines: Array = [
		(
			"Seclusion digest: %d death(s), %d breakthrough(s), %d succession(s), %d war(s), %d territory change(s)."
			% [
				int(totals.deaths),
				int(totals.breakthroughs),
				int(totals.successions),
				int(totals.wars),
				int(totals.territory_transfers)
			]
		)
	]
	var shown: int = mini(relevant.size(), maxi(1, max_lines - 1))
	var emitted_ids: Array = []
	for i in shown:
		lines.append("  [Y%d] %s" % [int(relevant[i].year), str(relevant[i].text)])
		emitted_ids.append(str(relevant[i].id))
	var truncated: int = maxi(0, relevant.size() - shown)
	if truncated > 0:
		lines.append("  and %d more in the log" % truncated)
	return {
		"totals": totals,
		"lines": lines,
		"total_events": relevant.size(),
		"truncated_count": truncated,
		"emitted_event_ids": emitted_ids,
	}


## Resolves a completed Phù Bảo sealing job when `pending_resolution` is true.
static func finish_sealing_step(
	s: Object, ev_start: int, seasons_spent: int, base_lines: Array, bchk: Dictionary = {}
) -> Dictionary:
	var elapsed: int = int(s._multi_run.get("elapsed_seasons", 0))
	var planned: int = int(s._multi_run.get("planned_seasons", elapsed))
	var draw_res: Dictionary = s.talismans.resolve_sealing(
		s.player, s.sheet(), s.rng, {"current_market": str(s._multi_run.get("current_market", ""))}
	)
	s._multi_run = {}
	s._multi_stop_latched = false
	s._bulk_end()
	if not bool(draw_res.get("ok", false)):
		return {
			"ok": false,
			"code": str(draw_res.get("code", "sealing_resolve_failed")),
			"reason": str(draw_res.get("reason", "failed to resolve sealing")),
			"done": true,
			"seasons_spent": seasons_spent,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": [str(draw_res.get("message", "Failed to resolve sealing."))],
		}
	var out_id: String = str(draw_res.get("item_id", ""))
	if bool(draw_res.get("success", false)):
		s._record_milestone("phu_bao_sealed")
		if s.quests != null and out_id != "":
			s.quests.on_item_crafted(s.player, out_id, s.season_index())
	var payload := {
		"success": bool(draw_res.get("success", false)),
		"tier": int(draw_res.get("tier", 2)),
		"sealed_art_id": str(draw_res.get("sealed_art_id", "")),
		"sealed_element": str(draw_res.get("sealed_element", "")),
		"pattern_id": str(draw_res.get("pattern_id", "")),
		"sealed_l4_pts": int(draw_res.get("sealed_l4_pts", 0)),
		"item_id": out_id,
		"origin_market": str(draw_res.get("origin_market", "")),
		"ink": int(draw_res.get("ink", 0)),
		"ink_net": int(draw_res.get("ink_net", 0)),
		"ink_fail_refund": int(draw_res.get("ink_fail_refund", 0)),
		"xp_gain": int(draw_res.get("xp_gain", 0)),
		"levels": int(draw_res.get("levels", 0)),
		"exhaustion_seasons": int(draw_res.get("exhaustion_seasons", 0)),
	}
	s._emit_event("phu_bao_sealed", payload)
	s.sync_player()
	s._bump_state_revision()
	var lines: Array = base_lines.duplicate()
	lines.push_front(str(draw_res.get("message", "")))
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": true,
		"paused": false,
		"stop_reason": "done",
		"done_reason": "completed",
		"elapsed_seasons": elapsed,
		"planned_seasons": planned,
		"seasons_remaining": 0,
		"seasons_spent": seasons_spent,
		"lifespan_warn_triggered": bool(bchk.get("lifespan_warn_triggered", false)),
		"lifespan_warn_reset": bool(bchk.get("lifespan_warn_reset", false)),
		"sealing_job": null,
		"result": draw_res,
		"success": payload.success,
		"item_id": out_id,
		"sealed_l4_pts": payload.sealed_l4_pts,
		"ink": payload.ink,
		"ink_net": payload.ink_net,
		"ink_fail_refund": payload.ink_fail_refund,
		"xp_gain": payload.xp_gain,
		"levels": payload.levels,
		"exhaustion_seasons": payload.exhaustion_seasons,
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


static func _cancel_sealing_job_internal(s: Object, reason: String) -> Dictionary:
	if s.player == null or s.db == null or s.talismans == null or not (s.player.sealing_job is Dictionary):
		return _multi_fail(
			"no_sealing_job",
			"no active sealing job",
			["No active Phù Bảo sealing job to cancel."],
			{"restored_ink": 0, "restored_items": []}
		)
	var ev_start: int = s._events.size()
	var cres: Dictionary = s.talismans.cancel_sealing(s.player)
	s.db.sync_purse(s.player.id)
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	if not p_rec.is_empty():
		p_rec["linh_thach"] = s.player.linh_thach
		p_rec["sealing_job"] = null
		s.db.put("people", p_rec)
	s.sync_player()
	var restored_items: Array = Array(cres.get("restored_items", [])).duplicate()
	s._emit_event(
		"sealing_cancelled",
		{"reason": reason, "restored_ink": int(cres.get("restored_ink", 0)), "restored_items": restored_items}
	)
	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": restored_items,
		"seasons_spent": 0,
		"sealing_job": null,
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": [str(cres.get("message", "Cancelled Phù Bảo sealing."))],
	}


## W1 Root Death-Cleanup Hook (talismans.md Rule 5d, AC-TL-12b, EPIC.md W1):
## invoked by `_end_life()` immediately after `sync_player()` and `p_rec = db.get_record("people", player.id)`
## and strictly BEFORE `_settle_player_purse()`, `db.items_on_death()`, and Continue-mode estate holding.
static func cancel_sealing_job_on_death(s: Object, p_rec: Dictionary) -> void:
	s._multi_run = {}
	s._multi_stop_latched = false
	s._bulk_end()
	if s.player == null or s.db == null or s.talismans == null:
		return
	if s.player.sealing_job == null and p_rec.get("sealing_job", null) is Dictionary:
		s.player.sealing_job = Character.normalize_sealing_job(p_rec.get("sealing_job", null))
	if not (s.player.sealing_job is Dictionary):
		return
	var cres: Dictionary = s.talismans.cancel_sealing(s.player)
	s.db.sync_purse(s.player.id)
	p_rec["linh_thach"] = s.player.linh_thach
	p_rec["sealing_job"] = null
	s.db.put("people", p_rec)
	s._emit_event(
		"sealing_cancelled",
		{
			"reason": "death",
			"restored_ink": int(cres.get("restored_ink", 0)),
			"restored_items": Array(cres.get("restored_items", [])).duplicate()
		}
	)


## Passive transient handle release for persistence (`to_dict` / `load_dict`) and `shutdown()` (Codex #07).
## NEVER triggers gameplay emergence, NEVER draws from `s.rng`, and NEVER cancels persisted `sealing_job`.
static func release_transient_multi_run(s: Object, replan: bool = false) -> void:
	if s == null:
		return
	s._multi_run = {}
	s._multi_stop_latched = false
	_end_bulk_replan(s, replan)


## Deliberately ends transient `_multi_run` without cancelling persisted Phù Bảo `sealing_job` by default.
## Fires Post-Seclusion Emergence only on deliberate retreat exit (`not opts.get("passive", false)`).
static func multi_end(s: Object, opts: Dictionary = {}) -> Dictionary:
	var passive: bool = bool(opts.get("passive", false))
	var cancel_sealing: bool = bool(opts.get("cancel_sealing", false))
	var replan: bool = bool(opts.get("replan_ratings", false)) or cancel_sealing
	if passive:
		release_transient_multi_run(s, replan)
		return {"ok": true, "code": "", "reason": "", "seasons_spent": 0, "events": [], "lines": [], "digest": {}}
	var run_kind: String = str(s._multi_run.get("kind", "")) if not s._multi_run.is_empty() else ""
	var run_elapsed: int = int(s._multi_run.get("elapsed_seasons", 0)) if not s._multi_run.is_empty() else 0
	var run_total_tv: float = float(s._multi_run.get("total_tu_vi", 0.0)) if not s._multi_run.is_empty() else 0.0
	var run_ret_tv: float = float(s._multi_run.get("retained_tu_vi", run_total_tv)) if not s._multi_run.is_empty() else 0.0
	var run_disc_tv: float = float(s._multi_run.get("discarded_tu_vi", 0.0)) if not s._multi_run.is_empty() else 0.0
	var run_stages: int = int(s._multi_run.get("total_stages", 0)) if not s._multi_run.is_empty() else 0
	var digest: Dictionary = (
		_compile_unemitted_seclusion_digest(s)
		if (not s._multi_run.is_empty() and run_elapsed >= 2)
		else {}
	)
	var run_uniq_ev: int = _unique_digest_event_count(s)
	var out: Dictionary = {
		"ok": true,
		"code": "",
		"reason": "",
		"seasons_spent": 0,
		"total_tu_vi": run_total_tv,
		"retained_tu_vi": run_ret_tv,
		"discarded_tu_vi": run_disc_tv,
		"stages_gained": run_stages,
		"completion_summary": _build_completion_summary(
			run_ret_tv, run_disc_tv, run_stages, run_uniq_ev, run_elapsed
		),
		"events": [],
		"lines": [],
		"digest": digest,
	}
	var min_s: int = post_seclusion_emergence_min_seasons(s.gd)
	if (run_kind == "closed_door" or run_kind == "retreat_until_ripe") and run_elapsed >= min_s:
		var em_lines: Array = []
		maybe_trigger_post_seclusion_emergence(s, run_elapsed, em_lines)
		if not em_lines.is_empty():
			out["lines"] = em_lines
	if cancel_sealing and s.player != null and s.player.sealing_job is Dictionary:
		out = _cancel_sealing_job_internal(s, "player_cancel")
		if not digest.is_empty():
			out["digest"] = digest
	s._multi_run = {}
	s._multi_stop_latched = false
	_end_bulk_replan(s, replan)
	return out
