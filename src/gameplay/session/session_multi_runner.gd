extends RefCounted
## Stepped multi-season commands (`seal_phu_bao`, `retreat_until_ripe`), boundary safety stops,
## and seclusion digest compiler (time-and-turn.md Rules 7-8, ADR-0006).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession] or [Advisor].

const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")


## (including focus >= 50% and Look-only lock), allocates one Formula I `_bulk_begin(planned_seasons)`
## rating budget, and initializes transient `_multi_run`.
## Action. Returns {ok, planned_seasons, preview, lines, events, ...}; a frontend calls it through run() (ADR-0006).
static func multi_begin(s: Object, kind: String, params: Dictionary = {}) -> Dictionary:
	if kind == "retreat_until_ripe":
		return _multi_begin_retreat_until_ripe(s, params)
	if kind != "seal_phu_bao":
		return {
			"ok": false,
			"code": "unsupported_kind",
			"reason": "unsupported multi-season kind '%s'" % kind,
			"seasons_spent": 0,
			"events": [],
			"lines": ["Unsupported multi-season command '%s'." % kind],
		}
	var g: Dictionary = s._guard_talisman_action(true)
	if not bool(g.ok):
		return g
	if not s._multi_run.is_empty() or s.player.sealing_job != null:
		return {
			"ok": false,
			"code": "multi_already_active",
			"reason": "a multi-season job is already active",
			"seasons_spent": 0,
			"events": [],
			"lines": ["A multi-season job is already in progress."],
		}
	var tier: int = int(params.get("tier", 2))
	var art_id: String = str(params.get("sealed_art_id", params.get("art_id", "")))
	var opts: Dictionary = {"season_time_used": s.season_time_used}
	for k in ["pattern_id", "material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids",
			"current_market", "art_def", "altar_level_eff", "seat_hall_success"]:
		if params.has(k):
			opts[k] = params[k]

	var ev_start: int = s._events.size()
	var r: Dictionary = s.talismans.begin_sealing(s.player, s.sheet(), tier, art_id, opts)
	if not bool(r.ok):
		return {
			"ok": false,
			"code": str(r.get("code", "")),
			"reason": str(r.get("reason", "")),
			"seasons_spent": 0,
			"events": [],
			"preview": Dictionary(r.get("preview", {})),
			"lines": [str(r.message)],
		}

	var planned: int = int((s.player.sealing_job as Dictionary).get("seasons_remaining", 2))
	s._bulk_begin(planned)
	var sh_start: StatSheet = s.sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh_start).total)
	var ls_warn_share: float = _lifespan_warn_share(s)
	var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - s.player.age) / ls_total <= ls_warn_share + 1e-9)
	var at_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
	s._multi_stop_latched = false
	s._multi_run = {
		"kind": "seal_phu_bao",
		"planned_seasons": planned,
		"elapsed_seasons": 0,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"health_stop_armed": s.player.vitality >= 0.50,
		"lifespan_warn_armed": (not ls_warn_now) or (not bool(params.get("lifespan_warn_acknowledged", false))),
		"started_at_bottleneck": at_bn,
		"was_at_bottleneck": at_bn,
		"digest_event_ids": [],
		"current_market": str(params.get("current_market", "")),
	}
	s._emit_event("sealing_started", {
		"tier": tier,
		"sealed_art_id": art_id,
		"sealed_element": str((s.player.sealing_job as Dictionary).get("sealed_element", "")),
		"pattern_id": str((s.player.sealing_job as Dictionary).get("pattern_id", "")),
		"seasons_remaining": planned,
		"reserved_ink": int((s.player.sealing_job as Dictionary).get("reserved_ink", 0)),
		"reserved_items": Array((s.player.sealing_job as Dictionary).get("reserved_items", [])).duplicate(),
	})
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
		"sealing_job": Character.normalize_sealing_job(s.player.sealing_job),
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
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_step_retreat_until_ripe(s, opts)
	if s._multi_run.is_empty() or str(s._multi_run.get("kind", "")) != "seal_phu_bao" or not (s.player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_multi_run",
			"reason": "no active stepped multi-season run",
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active stepped multi-season run."],
		}
	if bool(s._multi_run.get("paused", false)):
		return {
			"ok": false,
			"code": "multi_paused",
			"reason": "stepped run is paused; call multi_continue() or multi_end()",
			"done": false,
			"paused": true,
			"stop_reason": str(s._multi_run.get("stop_reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": ["Stepped sealing run is paused; continue or cancel first."],
		}
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"stop_reason": "blocking_event",
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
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
	var digest_ids: Array = Array(s._multi_run.get("digest_event_ids", []))
	digest_ids.append_array(Array(p.get("news", [])))
	s._multi_run["digest_event_ids"] = digest_ids
	var lines: Array = s._news_lines(Array(p.get("news", [])))

	# Terminal death path: _end_life() already executed W1 root death-cleanup hook BEFORE purse/items settlement.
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

	# Advance remaining count; on final tick (rem_before == 1), set seasons_remaining = 0 AND
	# pending_resolution = true strictly BEFORE boundary trigger checks (talismans.md Rule 5d, AC-TL-12b).
	var rem_after: int = maxi(0, rem_before - 1)
	job["seasons_remaining"] = rem_after
	if rem_after == 0:
		job["pending_resolution"] = true
	s.sync_player()

	# Drain mandatory queued events / due follow-ups at the season boundary (time-and-turn.md Rule 7).
	lines.append_array(_drain_seclusion_wakeups(s, opts))

	var bchk: Dictionary = _evaluate_multi_boundary_stops(s, realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	if stop_reason != "":
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = stop_reason
		s.sync_player()
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": stop_reason,
			"done_reason": "",
			"elapsed_seasons": int(s._multi_run.get("elapsed_seasons", 0)),
			"planned_seasons": int(s._multi_run.get("planned_seasons", 0)),
			"seasons_remaining": rem_after,
			"seasons_spent": 1,
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"sealing_job": Character.normalize_sealing_job(s.player.sealing_job),
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	if bool(job.get("pending_resolution", false)):
		return finish_sealing_step(s, ev_start, 1, lines, bchk)

	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"done": false,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"elapsed_seasons": int(s._multi_run.get("elapsed_seasons", 0)),
		"planned_seasons": int(s._multi_run.get("planned_seasons", 0)),
		"seasons_remaining": rem_after,
		"seasons_spent": 1,
		"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
		"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
		"sealing_job": Character.normalize_sealing_job(s.player.sealing_job),
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


## Resumes a paused stepped multi-season run (`retreat_until_ripe` or `seal_phu_bao`) or a detached
## persisted `sealing_job` after reload (time-and-turn.md Rules 7 & 8, talismans.md Rule 5d).
## Preserves edge-trigger latches and never re-triggers closed-door Season-1 warm-up.
## Action. Returns {ok, done, paused, stop_reason, seasons_spent, ...}; a frontend calls it through run() (ADR-0006).
static func multi_continue(s: Object) -> Dictionary:
	var g: Dictionary = s._guard(false)
	if not bool(g.ok):
		var gr: String = s._guard_reason(g)
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Resolve the pending decision before continuing."))],
		}
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "retreat_until_ripe":
		return _multi_continue_retreat_until_ripe(s)
	if not (s.player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_multi_run",
			"reason": "no paused multi-season job to continue",
			"done": true,
			"seasons_spent": 0,
			"events": [],
			"lines": ["No paused multi-season job to continue."],
		}
	var job: Dictionary = s.player.sealing_job as Dictionary
	var ev_start: int = s._events.size()

	# Final-boundary resume (seasons_remaining == 0, pending_resolution == true): Drawn in 0 extra seasons!
	if bool(job.get("pending_resolution", false)):
		return finish_sealing_step(s, ev_start, 0, [])

	var rem: int = int(job.get("seasons_remaining", 0))
	if rem <= 0:
		job["pending_resolution"] = true
		return finish_sealing_step(s, ev_start, 0, [])

	if s._multi_run.is_empty():
		var tier: int = clampi(int(job.get("tier", 2)), 2, 4)
		var total_planned: int = maxi(rem, s.talismans.phu_bao_seasons_for(tier))
		s._bulk_begin(rem)
		var sh_now: StatSheet = s.sheet()
		var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh_now).total)
		var ls_warn_share: float = _lifespan_warn_share(s)
		var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - s.player.age) / ls_total <= ls_warn_share + 1e-9)
		var at_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
		s._multi_stop_latched = false
		s._multi_run = {
			"kind": "seal_phu_bao",
			"planned_seasons": total_planned,
			"elapsed_seasons": maxi(0, total_planned - rem),
			"paused": false,
			"stop_reason": "",
			"done_reason": "",
			"health_stop_armed": s.player.vitality >= 0.50,
			"lifespan_warn_armed": not ls_warn_now,
			"started_at_bottleneck": at_bn,
			"was_at_bottleneck": at_bn,
			"digest_event_ids": [],
			"current_market": "",
		}
	else:
		s._multi_run["paused"] = false
		s._multi_run["stop_reason"] = ""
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
		"elapsed_seasons": int(s._multi_run.get("elapsed_seasons", 0)),
		"planned_seasons": int(s._multi_run.get("planned_seasons", rem)),
		"seasons_remaining": rem,
		"seasons_spent": 0,
		"sealing_job": Character.normalize_sealing_job(s.player.sealing_job),
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": ["Resumed Phù Bảo sealing (%d season(s) remaining)." % rem],
	}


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
		return {
			"ok": false,
			"code": gr,
			"reason": gr,
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": Array(g.get("lines", [])),
		}
	if bool(opts.get("enforce_look_only", false)):
		var blk: Dictionary = s.pending_blocker()
		if str(blk.get("kind", "none")) != "none":
			return {
				"ok": false,
				"code": "look_only_lock",
				"reason": str(blk.get("kind", "event")),
				"restored_ink": 0,
				"restored_items": [],
				"seasons_spent": 0,
				"events": [],
				"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
			}
	if not (s.player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active Phù Bảo sealing job to cancel."],
		}
	return multi_end(s, {"cancel_sealing": true})


static func _lifespan_warn_share(s: Object) -> float:
	if s.gd != null and s.gd.registry != null and s.gd.registry.has_file("session_advisor"):
		return float(s.gd.file("session_advisor").get("lifespan_warn_share", 0.10))
	if s.gd != null:
		return float(s.gd.session().get("lifespan_warn_share", 0.10))
	return 0.10


static func _drain_seclusion_wakeups(s: Object, opts: Dictionary) -> Array:
	var lines: Array = []
	if s.life_over:
		return lines
	# Scheduled NPC follow-ups (e.g. overdue loan collection; Rule 7 commitment guard #3)
	if not s.has_pending_event() and not s.has_pending_mercy() and s.db != null and s.templates != null and s.validator != null:
		var fu: Dictionary = InteractionService.pop_due_followup(s.db, s.season_index())
		if not fu.is_empty():
			var fu_npc: Dictionary = s.db.get_record("people", str(fu.get("npc_id", "")))
			if not fu_npc.is_empty() and bool(fu_npc.get("alive", false)):
				var ctx: Dictionary = s.event_context()
				var raw_fu: Dictionary = s.templates.generate_for_npc(ctx, fu_npc, s.rng, str(fu.get("template_id", "")))
				if not raw_fu.is_empty():
					var norm_fu: Dictionary = s.validator.normalize(raw_fu, ctx, s.rng, str(raw_fu.source))
					if bool(norm_fu.ok):
						s.pending_event = norm_fu.event
						s.pending_meta = {"source": str(norm_fu.event.source), "warnings": norm_fu.warnings, "llm_error": ""}
						lines.append("*** EVENT: %s ***" % str(s.pending_event.get("title", "event")))
	# Mandatory queued events (no random pulse rolls in closed-door mode)
	if not s.has_pending_event() and not s.has_pending_mercy() and s.event_engine != null:
		var next_ev: Dictionary = s.event_engine.drain_queue(s.player, s.sheet(), s.rng, s.year, s.season, s._event_extras())
		if not next_ev.is_empty():
			lines.append_array(s._activate_engine_event(next_ev, {"queued": true}))
	if opts.has("boundary_event") and opts["boundary_event"] is Dictionary and not (opts["boundary_event"] as Dictionary).is_empty() and not s.has_pending_event():
		lines.append_array(s._activate_engine_event((opts["boundary_event"] as Dictionary).duplicate(true), {"source": "boundary_trigger"}))
	return lines


static func _evaluate_multi_boundary_stops(s: Object, realm_before: int, opts: Dictionary) -> Dictionary:
	var stop_reason: String = ""
	var ls_triggered: bool = false
	var ls_reset: bool = false
	var sh_now: StatSheet = s.sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh_now).total)
	var ls_warn_share: float = _lifespan_warn_share(s)
	var ls_warn: bool = (ls_total <= 0.0) or ((ls_total - s.player.age) / ls_total <= ls_warn_share + 1e-9)
	var was_bn: bool = bool(s._multi_run.get("was_at_bottleneck", false))
	var now_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
	var suppress_bn: bool = bool(s._multi_run.get("suppress_bottleneck_stop", false)) and bool(s._multi_run.get("started_at_bottleneck", false))
	s._multi_run["was_at_bottleneck"] = now_bn

	# Re-arm hysteresis / edge-trigger latches when condition clears.
	if s.player.vitality >= 0.50:
		s._multi_run["health_stop_armed"] = true
	if (not ls_warn) and not bool(s._multi_run.get("lifespan_warn_armed", true)):
		s._multi_run["lifespan_warn_armed"] = true
		ls_reset = true

	# Exact priority order (time-and-turn.md Rule 7, hud.md:636-644):
	# 1. death (handled before calling) -> 2. blocking_event -> 3. fight -> 4. breakthrough ->
	# 5. bottleneck (edge; suppressed when already at bottleneck in retreat_until_ripe) ->
	# 6. lifespan_warning (edge) -> 7. health_below_half (hysteresis) -> 8. player_stop.
	if s.has_pending_event() or s.has_pending_mercy() or not s.pending_perk_offer.is_empty() or s.has_pending_way_glimpse():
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

	return {
		"stop_reason": stop_reason,
		"lifespan_warn_triggered": ls_triggered,
		"lifespan_warn_reset": ls_reset,
	}


# --- Stepped Retreat Until Ripe (time-and-turn.md Rule 8, AC-TT-28) -----------------

static func _virtual_herb_pool_snapshot(s: Object, sh: StatSheet) -> Array:
	var pool: Array = []
	if s.db == null or s.player == null or s.gd == null:
		return pool
	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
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
			delta_s = (1.0 / float(spy)) * h * fg
			if has_sg and fg > 0.0 and not bool(it.get("spirit_garden_applied", false)):
				sg_bonus = delta_s
			source = "plot"
		elif p_idx >= max_plots:
			delta_s = 0.0
			source = "frozen"
		elif has_cap12:
			delta_s = (1.0 / float(spy)) * h * cap12_rate
			source = "cap12_bag"
		var els: Array = ItemFactory.herb_elements(hdef) if not hdef.is_empty() else []
		pool.append({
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
		})
	return pool


static func _virtual_pool_satisfies(gd: GameData, recipe: Dictionary, pool: Array) -> Dictionary:
	var used: Dictionary = {}
	var chosen: Array = []
	var missing: Array = []
	var ings: Array = Array(recipe.get("ingredients", []))
	# Sort youngest first for deterministic Alchemy.find_ingredients parity on main herbs
	var sorted_pool: Array = pool.duplicate()
	sorted_pool.sort_custom(func(a, b):
		if not is_equal_approx(float(a.age), float(b.age)):
			return float(a.age) < float(b.age)
		return str(a.id) < str(b.id))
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
			if used.has(item.id) or str(item.template) != want_tpl or float(item.age) < min_a - 1e-9:
				continue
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
			if used.has(item.id) or _PlantPlan.is_main_herb_of(recipe, str(item.template)):
				continue
			if not (item.elements as Array).has(el):
				continue
			var v: float = Alchemy.value_at(gd, str(item.template), float(item.age))
			if v <= 0.0:
				continue
			cands.append({"id": item.id, "el_count": int(item.el_count), "value": v, "age": float(item.age)})
		cands.sort_custom(func(a, b):
			if int(a.el_count) != int(b.el_count):
				return int(a.el_count) < int(b.el_count)
			if not is_equal_approx(float(a.value), float(b.value)):
				return float(a.value) > float(b.value)
			return str(a.id) < str(b.id))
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
		return {
			"ok": false,
			"code": code,
			"reason": code,
			"missing": missing,
			"seasons_spent": 0,
			"events": [],
			"lines": [msg],
		}
	if s.db == null or s.player == null or s.gd == null:
		return fail.call("no_game", "No game in progress.")
	if not is_preview:
		var g: Dictionary = s._guard(true)
		if not bool(g.ok):
			var gr: String = s._guard_reason(g)
			return fail.call(gr, str(Array(g.get("lines", ["Cannot retreat now."]))[0]))
		if not s._multi_run.is_empty() or s.player.sealing_job != null:
			return fail.call("multi_already_active", "A multi-season job is already in progress.")
	# 1. at_max_realm (ONLY when recipe_id == "")
	var recipe: Dictionary = {}
	if recipe_id == "":
		if CultivationRules.is_capped(s.player, s.gd) or s.player.realm_index >= s.gd.realms().size() - 1:
			return fail.call("at_max_realm", "You are already at the highest realm; pass an explicit recipe id to retreat for a non-breakthrough pill.")
		var tag: String = str(s.gd.realm(s.player.realm_index + 1).entry_requirement.item_tag)
		recipe = _PlantPlan.recipe_for_tag(s.gd, tag)
		if recipe.is_empty():
			return fail.call("unknown_recipe", "No breakthrough pill recipe found for the next realm.")
	else:
		recipe = s.gd.recipe(recipe_id)
		if recipe.is_empty():
			return fail.call("unknown_recipe", "Unknown recipe '%s'." % recipe_id)
	# 2. unsafe_location
	if not s.is_safe_seclusion_location():
		return fail.call("unsafe_location", "You cannot enter closed-door seclusion here; return to your home, a settled town/city, or your sect seat.")
	# 3. insufficient_focus_time (Rule 7 commitment guard #4: focus_yield_share >= 0.50 -> season_time_used <= 0.50)
	var f_yield: float = InteractionRules.focus_yield_share(s.season_time_used)
	if f_yield < 0.50 - 1e-9:
		return fail.call("insufficient_focus_time", "Insufficient focus time left this season (%.0f%%; requires at least 50%%)." % (f_yield * 100.0))
	# 4a. Non-herb prerequisites (Alchemy mastery & non-breakthrough fuel)
	var missing_prereqs: Array = []
	if s.player.skill_level(Alchemy.SKILL) + 1 < int(recipe.get("min_level", 1)):
		missing_prereqs.append("Đan Đạo level %d required (you have %d)" % [int(recipe.min_level), s.player.skill_level(Alchemy.SKILL)])
	var fuel_lt: int = s.alchemy.fuel(recipe) if s.alchemy != null else 0
	if fuel_lt > s.player.linh_thach:
		missing_prereqs.append("Cauldron fuel requires %d LT (you have %d)" % [fuel_lt, s.player.linh_thach])
	if not missing_prereqs.is_empty():
		return fail.call("missing_non_growing_prereq", "Missing prerequisites: %s." % "; ".join(PackedStringArray(missing_prereqs)), missing_prereqs)

	var sh: StatSheet = s.sheet()
	var pool: Array = _virtual_herb_pool_snapshot(s, sh)

	# 5. already_ripe (scoped strictly to the requested recipe's virtual pool; never blocked by holding a prior pill!)
	var now_sat: Dictionary = _virtual_pool_satisfies(s.gd, recipe, pool)
	if bool(now_sat.ok):
		return fail.call("already_ripe", "Herbs for %s are already ripe in your field and inventory." % str(recipe.get("name", recipe.id)))

	# 6. zero_herb_growth
	var h: float = maxf(0.0, CharacterRules.herb_growth(s.player, s.gd, sh).total)
	if h <= 0.0:
		return fail.call("zero_herb_growth", "No herb can ripen at current growth (h = 0).")

	# 4b. Supply-reachability partition: recipe_ripe vs batch_ripe vs missing_non_growing_prereq vs zero_herb_growth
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
		var n_stalled_planted: int = 0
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
				n_stalled_planted += 1
		if n_qual_now < qty:
			if aging_items.is_empty():
				if n_stalled_planted > 0:
					zero_fit_blocked = true
				else:
					missing_prereqs.append("No aging %s planted (need %d >= %.0fy, have %d ripe)" % [str(s.gd.herb(want_tpl).get("name", want_tpl)), qty, min_a, n_qual_now])
			elif n_qual_now + aging_items.size() < qty:
				batch_slots.append({
					"herb": want_tpl,
					"name": str(s.gd.herb(want_tpl).get("name", want_tpl)),
					"min_age": min_a,
					"qty": qty,
					"n_qual_now": n_qual_now,
					"n_aging": aging_items.size(),
				})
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
			if reserved_check.has(item.id) or _PlantPlan.is_main_herb_of(recipe, str(item.template)):
				continue
			if not (item.elements as Array).has(el):
				continue
			cur_v += Alchemy.value_at(s.gd, str(item.template), float(item.age))
			if float(item.delta_s) > 0.0:
				has_aging_c = true
			elif int(item.plot) >= 0:
				has_stalled_c = true
		if cur_v < need_v - 1e-9:
			if not has_aging_c:
				if has_stalled_c:
					zero_fit_blocked = true
				else:
					missing_prereqs.append("No aging %s companion herb planted (need %.0f, have %.0f)" % [s.gd.element_name(el), need_v, cur_v])

	if not missing_prereqs.is_empty():
		return fail.call("missing_non_growing_prereq", "Missing growing herbs: %s." % "; ".join(PackedStringArray(missing_prereqs)), missing_prereqs)
	if zero_fit_blocked:
		return fail.call("zero_herb_growth", "Planted target herbs have zero growth rate at this home (fit_growth <= 0).")

	var target_mode: String = "batch_ripe" if not batch_slots.is_empty() else "recipe_ripe"

	# Deterministic season-by-season projection on a pure local copy of pool (0 DB writes, 0 RNG draws).
	var sim_pool: Array = pool.duplicate(true)
	var proj_k: int = 0
	var max_proj: int = 4000
	while proj_k < max_proj:
		proj_k += 1
		for item in sim_pool:
			if float(item.delta_s) > 0.0:
				var extra_sg: float = float(item.get("sg_bonus", 0.0)) if proj_k == 1 else 0.0
				item["age"] = float(item.age) + float(item.delta_s) + extra_sg
		if target_mode == "batch_ripe":
			var all_batch_ripe: bool = true
			for bid in batch_item_ids:
				var found: bool = false
				for item in sim_pool:
					if str(item.id) == str(bid):
						found = true
						if float(item.age) < float(batch_min_ages[bid]) - 1e-9:
							all_batch_ripe = false
						break
				if not found:
					all_batch_ripe = false
				if not all_batch_ripe:
					break
			if all_batch_ripe:
				break
		else:
			if bool(_virtual_pool_satisfies(s.gd, recipe, sim_pool).ok):
				break

	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var max_y: int = maxi(1, int(s.gd.session().closed_door.max_years))
	var cap_seasons: int = max_y * spy
	var inv_seasons: int = mini(proj_k, cap_seasons)
	var cap7_mult: float = clampf(float(s.gd.capability(7).params.age_mult), 1e-6, 1.0) if s.player.has_capability(7) else 1.0
	# Factor Season-1 warm-up (1.0x aging on season 1; cap7_mult from season 2+)
	var inv_life_years: float = (1.0 + float(maxi(0, inv_seasons - 1)) * cap7_mult) / float(spy) if inv_seasons >= 1 else 0.0
	var total_life_years: float = (1.0 + float(maxi(0, proj_k - 1)) * cap7_mult) / float(spy) if proj_k >= 1 else 0.0
	var l_cap: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh).total)
	var age_end: float = s.player.age + inv_life_years
	var fatal_year: int = -1
	if s.player.age + total_life_years >= l_cap:
		var rem_y: float = maxf(0.0, l_cap - s.player.age)
		fatal_year = s.year + int(ceil(rem_y))
	var ripe_herbs_preview: Array = []
	for item in sim_pool:
		if float(item.delta_s) > 0.0:
			ripe_herbs_preview.append({
				"id": str(item.id),
				"template": str(item.template),
				"name": str(item.name),
				"plot": int(item.plot),
				"source": str(item.source),
				"projected_age": float(item.age),
			})
	var chunk_note: String = ""
	if proj_k > cap_seasons:
		chunk_note = "Runs up to %d seasons (%d years) per stretch; Continue resumes without re-triggering Season-1 warm-up." % [cap_seasons, max_y]
	var batch_note: String = ""
	if target_mode == "batch_ripe" and not batch_slots.is_empty():
		var bs: Dictionary = batch_slots[0]
		batch_note = "%d/%d %s ripe in %d seasons — harvest & replant final wave." % [int(bs.n_qual_now) + int(bs.n_aging), int(bs.qty), str(bs.name), proj_k]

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
		"age_end": age_end,
		"fatal_year": fatal_year,
		"risk_band": "can_kill" if fatal_year >= 0 else "none",
		"can_kill": fatal_year >= 0,
		"ripe_herbs": ripe_herbs_preview,
		"batch_slots": batch_slots,
		"batch_item_ids": batch_item_ids,
		"batch_min_ages": batch_min_ages,
		"batch_note": batch_note,
		"chunk_note": chunk_note,
		"stops": ["death", "blocking_event", "fight", "breakthrough", "lifespan_warning", "health_below_half", "player_stop"],
		"lines": [],
	}


static func _multi_begin_retreat_until_ripe(s: Object, params: Dictionary) -> Dictionary:
	var recipe_id: String = str(params.get("recipe_id", ""))
	var analysis: Dictionary = analyze_retreat_until_ripe(s, recipe_id, false)
	if not bool(analysis.ok):
		return analysis
	var inv_seasons: int = int(analysis.invocation_seasons)
	var proj_total: int = int(analysis.projected_seasons_total)
	var cap_seasons: int = int(analysis.cap_seasons)
	s._bulk_begin(inv_seasons)
	var sh_start: StatSheet = s.sheet()
	var ls_total: float = maxf(0.0, CultivationRules.lifespan(s.player, s.gd, sh_start).total)
	var ls_warn_share: float = _lifespan_warn_share(s)
	var ls_warn_now: bool = (ls_total <= 0.0) or ((ls_total - s.player.age) / ls_total <= ls_warn_share + 1e-9)
	var at_bn: bool = CultivationRules.at_bottleneck(s.player, s.gd)
	s._multi_stop_latched = false
	s._multi_run = {
		"kind": "retreat_until_ripe",
		"recipe_id": str(analysis.recipe_id),
		"recipe_name": str(analysis.recipe_name),
		"target_mode": str(analysis.target_mode),
		"batch_item_ids": Array(analysis.batch_item_ids).duplicate(),
		"batch_min_ages": Dictionary(analysis.batch_min_ages).duplicate(true),
		"planned_seasons": inv_seasons,
		"projected_seasons_total": proj_total,
		"cap_seasons": cap_seasons,
		"elapsed_seasons": 0,
		"chunk_elapsed": 0,
		"start_age": s.player.age,
		"paused": false,
		"stop_reason": "",
		"done_reason": "",
		"health_stop_armed": s.player.vitality >= 0.50,
		"lifespan_warn_armed": (not ls_warn_now) or (not bool(params.get("lifespan_warn_acknowledged", false))),
		"started_at_bottleneck": at_bn,
		"was_at_bottleneck": at_bn,
		"suppress_bottleneck_stop": true,
		"digest_event_ids": [],
	}
	s._bump_state_revision()
	var intro: String = "Entering closed-door retreat until %s is ripe (%d season(s) projected%s)." % [
		str(analysis.recipe_name),
		proj_total,
		("; chunk cap %d" % cap_seasons) if proj_total > cap_seasons else "",
	]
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
	var rid: String = str(s._multi_run.get("recipe_id", ""))
	var recipe: Dictionary = s.gd.recipe(rid)
	if recipe.is_empty():
		return {"done_reason": "", "ripe_herbs": []}
	var sh: StatSheet = s.sheet()
	var pool: Array = _virtual_herb_pool_snapshot(s, sh)
	var sat: Dictionary = _virtual_pool_satisfies(s.gd, recipe, pool)
	if bool(sat.ok):
		var chosen_set: Dictionary = {}
		for cid in Array(sat.items):
			chosen_set[str(cid)] = true
		var ripe_h: Array = []
		for item in pool:
			if chosen_set.has(str(item.id)):
				ripe_h.append({"id": str(item.id), "template": str(item.template), "name": str(item.name), "plot": int(item.plot), "age": float(item.age), "source": str(item.source)})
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
				ripe_h.append({
					"id": str(bid),
					"template": str(it_rec.get("template", "")),
					"name": str(it_rec.get("name", "")),
					"plot": int(it_rec.get("plot", -1)),
					"age": age_v,
				})
			if all_ripe and not ripe_h.is_empty():
				return {"done_reason": "batch_ripe", "ripe_herbs": ripe_h}
	return {"done_reason": "", "ripe_herbs": []}


static func _multi_step_retreat_until_ripe(s: Object, opts: Dictionary) -> Dictionary:
	if bool(s._multi_run.get("paused", false)):
		return {
			"ok": false,
			"code": "multi_paused",
			"reason": "stepped retreat is paused; call multi_continue() or multi_end()",
			"done": false,
			"paused": true,
			"stop_reason": str(s._multi_run.get("stop_reason", "")),
			"done_reason": str(s._multi_run.get("done_reason", "")),
			"seasons_spent": 0,
			"events": [],
			"lines": ["Stepped retreat is paused; continue or end first."],
		}
	var blk: Dictionary = s.pending_blocker()
	if str(blk.get("kind", "none")) != "none":
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": str(blk.get("kind", "event")),
			"done": false,
			"paused": true,
			"stop_reason": "blocking_event",
			"done_reason": "",
			"seasons_spent": 0,
			"events": [],
			"lines": [str(blk.get("reason", "Locked while a blocking decision is waiting."))],
		}
	if bool(opts.get("player_stop", false)):
		s._multi_stop_latched = true

	var ev_start: int = s._events.size()
	var realm_before: int = s.player.realm_index
	var elapsed_before: int = int(s._multi_run.get("elapsed_seasons", 0))
	var chunk_elapsed_before: int = int(s._multi_run.get("chunk_elapsed", 0))
	var cap_seasons: int = int(s._multi_run.get("cap_seasons", 200))
	var is_warmup: bool = (elapsed_before == 0)

	# Formula I mid-retreat debuff overshoot protection: on or past the final planned season of a chunk
	# (`_bulk_left <= 1`, since `_pass_season` decrements `_bulk_left` before `_start_ratings()`),
	# arm `_bulk_overshoot = true` so internal overshoot seasons plan `budget = 0` (keeping total internal
	# fights `<= season_fight_budget`); if this season completes the run, lines below cancel the 0-budget
	# batch and replan the idle batch at full `season_fight_budget`.
	if s.ratings_on() and s._bulk_left <= 1 and chunk_elapsed_before < cap_seasons:
		s._bulk_overshoot = true

	var p: Dictionary = s._pass_season("closed_door", -1.0, is_warmup)
	var elapsed_now: int = elapsed_before + 1
	var chunk_elapsed_now: int = chunk_elapsed_before + 1
	s._multi_run["elapsed_seasons"] = elapsed_now
	s._multi_run["chunk_elapsed"] = chunk_elapsed_now
	var digest_ids: Array = Array(s._multi_run.get("digest_event_ids", []))
	digest_ids.append_array(Array(p.get("news", [])))
	s._multi_run["digest_event_ids"] = digest_ids
	var lines: Array = s._news_lines(Array(p.get("news", [])))

	# 1. Terminal death check
	if bool(p.get("died", false)) or s.life_over or not s.player.alive:
		var start_age_d: float = float(s._multi_run.get("start_age", s.player.age))
		var planned_d: int = int(s._multi_run.get("planned_seasons", elapsed_now))
		var rid_d: String = str(s._multi_run.get("recipe_id", ""))
		var digest_d: Dictionary = _compile_seclusion_digest(s, digest_ids) if elapsed_now >= 2 else {}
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
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age_d,
			"planned_seasons": planned_d,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_d,
			"ripe_herbs": [],
			"lifespan_warn_triggered": false,
			"lifespan_warn_reset": false,
			"digest": digest_d,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# Drain mandatory queued events / due follow-ups (no random pulses in closed-door)
	lines.append_array(_drain_seclusion_wakeups(s, opts))

	# 2-8. Boundary safety stops in exact hud.md priority order
	var bchk: Dictionary = _evaluate_multi_boundary_stops(s, realm_before, opts)
	var stop_reason: String = str(bchk.stop_reason)
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))
	var planned_now: int = int(s._multi_run.get("planned_seasons", elapsed_now))
	var rid_now: String = str(s._multi_run.get("recipe_id", ""))
	if stop_reason != "":
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = stop_reason
		var digest_p: Dictionary = _compile_seclusion_digest(s, digest_ids) if elapsed_now >= 2 else {}
		lines.append("Retreat paused (%s) after %d season(s)." % [stop_reason, elapsed_now])
		if not digest_p.is_empty():
			lines.append_array(Array(digest_p.get("lines", [])))
		s.sync_player()
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": stop_reason,
			"done_reason": "",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": [],
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_p,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# 9a. Ripe / batch_ripe completion (zero auto-harvest!)
	var ripe_chk: Dictionary = _check_retreat_ripe_status(s)
	var done_reason: String = str(ripe_chk.done_reason)
	if done_reason != "":
		var digest_done: Dictionary = _compile_seclusion_digest(s, digest_ids) if elapsed_now >= 2 else {}
		var had_bulk: bool = (s._bulk_left > 0) or s._bulk_overshoot
		s._multi_run = {}
		s._multi_stop_latched = false
		if had_bulk and s._rating_batch != null and not s.life_over and s.ratings_on():
			s._rating_batch.cancel()
			s._rating_batch.finish()
			s._rating_batch = null
			s._bulk_end()
			s._start_ratings()
		else:
			s._bulk_end()
		lines.append("Retreat finished (%s) after %d season(s); herbs remain in plots ready to harvest." % [done_reason, elapsed_now])
		if not digest_done.is_empty():
			lines.append_array(Array(digest_done.get("lines", [])))
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "done",
			"done_reason": done_reason,
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": Array(ripe_chk.ripe_herbs).duplicate(true),
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_done,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

	# 9b. Per-invocation chunk cap (K > 200 -> pause at cap_reached; Continue resumes without Season-1 warm-up!)
	if chunk_elapsed_now >= cap_seasons:
		var digest_cap: Dictionary = _compile_seclusion_digest(s, digest_ids) if elapsed_now >= 2 else {}
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = "done"
		s._multi_run["done_reason"] = "cap_reached"
		var had_bulk_cap: bool = (s._bulk_left > 0) or s._bulk_overshoot
		if had_bulk_cap and s._rating_batch != null and not s.life_over and s.ratings_on():
			s._rating_batch.cancel()
			s._rating_batch.finish()
			s._rating_batch = null
			s._bulk_end()
			s._start_ratings()
		else:
			s._bulk_end()
		lines.append("Seclusion chunk cap reached (%d seasons); press Continue to resume waiting." % cap_seasons)
		if not digest_cap.is_empty():
			lines.append_array(Array(digest_cap.get("lines", [])))
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": "done",
			"done_reason": "cap_reached",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age,
			"planned_seasons": planned_now,
			"seasons_spent": 1,
			"ripe_recipe_id": rid_now,
			"ripe_herbs": [],
			"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
			"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
			"digest": digest_cap,
			"events": s._events.slice(ev_start).duplicate(true),
			"lines": lines,
		}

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
		"years_elapsed": s.player.age - start_age,
		"planned_seasons": planned_now,
		"seasons_spent": 1,
		"ripe_recipe_id": rid_now,
		"ripe_herbs": [],
		"lifespan_warn_triggered": bool(bchk.lifespan_warn_triggered),
		"lifespan_warn_reset": bool(bchk.lifespan_warn_reset),
		"digest": {},
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


static func _multi_continue_retreat_until_ripe(s: Object) -> Dictionary:
	var rid: String = str(s._multi_run.get("recipe_id", ""))
	var elapsed_now: int = int(s._multi_run.get("elapsed_seasons", 0))
	var start_age: float = float(s._multi_run.get("start_age", s.player.age))
	# If herbs already became ripe on the paused boundary, finish cleanly in 0 extra seasons.
	var ripe_chk: Dictionary = _check_retreat_ripe_status(s)
	if str(ripe_chk.done_reason) != "":
		var digest_done: Dictionary = _compile_seclusion_digest(s, Array(s._multi_run.get("digest_event_ids", []))) if elapsed_now >= 2 else {}
		var had_bulk: bool = (s._bulk_left > 0) or s._bulk_overshoot
		var planned_f: int = int(s._multi_run.get("planned_seasons", elapsed_now))
		s._multi_run = {}
		s._multi_stop_latched = false
		if had_bulk and s._rating_batch != null and not s.life_over and s.ratings_on():
			s._rating_batch.cancel()
			s._rating_batch.finish()
			s._rating_batch = null
			s._bulk_end()
			s._start_ratings()
		else:
			s._bulk_end()
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": true,
			"paused": false,
			"stop_reason": "done",
			"done_reason": str(ripe_chk.done_reason),
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age,
			"planned_seasons": planned_f,
			"seasons_spent": 0,
			"ripe_recipe_id": rid,
			"ripe_herbs": Array(ripe_chk.ripe_herbs).duplicate(true),
			"digest": digest_done,
			"events": [],
			"lines": ["Herbs are already ripe (%s)." % str(ripe_chk.done_reason)],
		}

	if str(s._multi_run.get("done_reason", "")) == "cap_reached":
		# Launch next chunk with fresh Formula I budget while keeping elapsed_seasons monotonic (no Season-1 warm-up!).
		var rem_preview: Dictionary = analyze_retreat_until_ripe(s, rid, true)
		var cap_seasons: int = int(s._multi_run.get("cap_seasons", 200))
		var next_chunk: int = mini(int(rem_preview.get("projected_seasons_total", cap_seasons)), cap_seasons) if bool(rem_preview.get("ok", false)) else cap_seasons
		next_chunk = maxi(1, next_chunk)
		s._bulk_begin(next_chunk)
		s._multi_run["chunk_elapsed"] = 0
		s._multi_run["planned_seasons"] = elapsed_now + next_chunk
		s._multi_run["digest_event_ids"] = []
	elif int(s._multi_run.get("chunk_elapsed", 0)) >= int(s._multi_run.get("cap_seasons", 200)):
		# A boundary pause (e.g. blocking_event) fired on the exact cap_seasons boundary: emit the
		# cap_reached pause cleanly in 0 extra seasons instead of overshooting cap_seasons by 1.
		var cap_s: int = int(s._multi_run.get("cap_seasons", 200))
		var digest_cap: Dictionary = _compile_seclusion_digest(s, Array(s._multi_run.get("digest_event_ids", []))) if elapsed_now >= 2 else {}
		var planned_cap: int = int(s._multi_run.get("planned_seasons", elapsed_now))
		s._multi_run["paused"] = true
		s._multi_run["stop_reason"] = "done"
		s._multi_run["done_reason"] = "cap_reached"
		var had_bulk_cap: bool = (s._bulk_left > 0) or s._bulk_overshoot
		if had_bulk_cap and s._rating_batch != null and not s.life_over and s.ratings_on():
			s._rating_batch.cancel()
			s._rating_batch.finish()
			s._rating_batch = null
			s._bulk_end()
			s._start_ratings()
		else:
			s._bulk_end()
		s._bump_state_revision()
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"done": false,
			"paused": true,
			"stop_reason": "done",
			"done_reason": "cap_reached",
			"elapsed_seasons": elapsed_now,
			"seasons_elapsed": elapsed_now,
			"years_elapsed": s.player.age - start_age,
			"planned_seasons": planned_cap,
			"seasons_spent": 0,
			"ripe_recipe_id": rid,
			"ripe_herbs": [],
			"digest": digest_cap,
			"events": [],
			"lines": ["Seclusion chunk cap reached (%d seasons); press Continue to resume waiting." % cap_s],
		}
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
		"ripe_recipe_id": rid,
		"events": [],
		"lines": ["Resumed retreat until %s is ripe." % str(s._multi_run.get("recipe_name", rid))],
	}


## Compiles a read-only grouped seclusion digest from logged WorldDB event IDs (living-world-tick.md Rule 17,
## time-and-turn.md Rule 7): totals by category, then lines grouped by known person (newest first),
## capped at `digest_lines_max = 12` with `"and N more in the log"`. Adds 0 events.
static func _compile_seclusion_digest(s: Object, event_ids: Array, max_lines: int = 12) -> Dictionary:
	var totals := {
		"deaths": 0,
		"breakthroughs": 0,
		"successions": 0,
		"wars": 0,
		"territory_transfers": 0,
	}
	if s.db == null or s.player == null:
		return {"totals": totals, "lines": [], "total_events": 0, "truncated_count": 0}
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
		var ppl: Array = Array(ev.get("people", []))
		var known_person: String = ""
		for pid in ppl:
			if known_ids.has(str(pid)) and str(pid) != s.player.id:
				known_person = str(pid)
				break
		var is_news: bool = bool(ev.get("news", false)) or str(ev.get("type", "")) in [
			"npc_death", "old_age_death", "tick_duel_kill", "npc_breakthrough", "breakthrough",
			"sect_succession", "sect_war", "war", "territory_transfer", "place_holder_changed",
		]
		if known_person == "" and not is_news:
			continue
		var etype: String = str(ev.get("type", ""))
		if etype.contains("death") or etype.contains("kill"):
			totals["deaths"] = int(totals["deaths"]) + 1
		elif etype.contains("breakthrough"):
			totals["breakthroughs"] = int(totals["breakthroughs"]) + 1
		elif etype.contains("succession"):
			totals["successions"] = int(totals["successions"]) + 1
		elif etype.contains("war"):
			totals["wars"] = int(totals["wars"]) + 1
		elif etype.contains("territory") or etype.contains("holder") or etype.contains("conquest"):
			totals["territory_transfers"] = int(totals["territory_transfers"]) + 1
		relevant.append({
			"id": eid,
			"year": int(ev.get("year", s.year)),
			"season": int(ev.get("season", s.season)),
			"person": known_person,
			"text": str(ev.get("text", etype)),
			"idx": relevant.size(),
		})

	# Sort newest first (year desc, season desc, original index desc), grouping known-person lines ahead of general news.
	relevant.sort_custom(func(a, b):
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
		return int(a.idx) > int(b.idx))

	var lines: Array = []
	lines.append("Seclusion digest: %d death(s), %d breakthrough(s), %d succession(s), %d war(s), %d territory change(s)." % [
		int(totals.deaths),
		int(totals.breakthroughs),
		int(totals.successions),
		int(totals.wars),
		int(totals.territory_transfers),
	])
	var body_cap: int = maxi(1, max_lines - 1)
	var shown: int = mini(relevant.size(), body_cap)
	for i in shown:
		var r: Dictionary = relevant[i]
		lines.append("  [Y%d] %s" % [int(r.year), str(r.text)])
	var truncated: int = maxi(0, relevant.size() - shown)
	if truncated > 0:
		lines.append("  and %d more in the log" % truncated)
	return {
		"totals": totals,
		"lines": lines,
		"total_events": relevant.size(),
		"truncated_count": truncated,
	}


## Resolves a completed Phù Bảo sealing job when `pending_resolution` is true.
static func finish_sealing_step(s: Object, ev_start: int, seasons_spent: int, base_lines: Array, bchk: Dictionary = {}) -> Dictionary:
	var elapsed: int = int(s._multi_run.get("elapsed_seasons", 0))
	var planned: int = int(s._multi_run.get("planned_seasons", elapsed))
	var cur_mkt: String = str(s._multi_run.get("current_market", ""))
	var draw_res: Dictionary = s.talismans.resolve_sealing(s.player, s.sheet(), s.rng, {"current_market": cur_mkt})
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
	s._emit_event("phu_bao_sealed", {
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
	})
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
		"success": bool(draw_res.get("success", false)),
		"item_id": out_id,
		"sealed_l4_pts": int(draw_res.get("sealed_l4_pts", 0)),
		"ink": int(draw_res.get("ink", 0)),
		"ink_net": int(draw_res.get("ink_net", 0)),
		"ink_fail_refund": int(draw_res.get("ink_fail_refund", 0)),
		"xp_gain": int(draw_res.get("xp_gain", 0)),
		"levels": int(draw_res.get("levels", 0)),
		"exhaustion_seasons": int(draw_res.get("exhaustion_seasons", 0)),
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": lines,
	}


static func _cancel_sealing_job_internal(s: Object, reason: String) -> Dictionary:
	if s.player == null or s.db == null or s.talismans == null or not (s.player.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"restored_ink": 0,
			"restored_items": [],
			"seasons_spent": 0,
			"events": [],
			"lines": ["No active Phù Bảo sealing job to cancel."],
		}
	var ev_start: int = s._events.size()
	var cres: Dictionary = s.talismans.cancel_sealing(s.player)
	s.db.sync_purse(s.player.id)
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	if not p_rec.is_empty():
		p_rec["linh_thach"] = s.player.linh_thach
		p_rec["sealing_job"] = null
		s.db.put("people", p_rec)
	s.sync_player()
	s._emit_event("sealing_cancelled", {
		"reason": reason,
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
	})
	s._bump_state_revision()
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
		"seasons_spent": 0,
		"sealing_job": null,
		"events": s._events.slice(ev_start).duplicate(true),
		"lines": [str(cres.get("message", "Cancelled Phù Bảo sealing."))],
	}


## W1 Root Death-Cleanup Hook (talismans.md Rule 5d, AC-TL-12b, EPIC.md W1):
## invoked by `_end_life()` immediately after `sync_player()` and `p_rec = db.get_record("people", player.id)`
## and strictly BEFORE `_settle_player_purse()`, `db.items_on_death()`, and Continue-mode estate holding.
## Restores `reserved_ink` onto BOTH `player.linh_thach` and `p_rec["linh_thach"]`, unflags/re-merges
## `reserved_items` by `stack_key`, clears `sealing_job = null`, burns 0 ink, and applies 0 exhaustion.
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
	s._emit_event("sealing_cancelled", {
		"reason": "death",
		"restored_ink": int(cres.get("restored_ink", 0)),
		"restored_items": Array(cres.get("restored_items", [])).duplicate(),
	})


## WITHOUT cancelling persisted Phù Bảo `sealing_job` by default (ADR-0011 Section 4, time-and-turn.md Rule 7).
## Pass `{"cancel_sealing": true}` to explicitly cancel an active `sealing_job` (`Cancelled` before `Drawn`),
## or `{"replan_ratings": true}` on early abort outside save/shutdown to replan ratings at full budget.
static func multi_end(s: Object, opts: Dictionary = {}) -> Dictionary:
	var cancel_sealing: bool = bool(opts.get("cancel_sealing", false))
	var replan: bool = bool(opts.get("replan_ratings", false)) or cancel_sealing
	var had_bulk_active: bool = (s._bulk_left > 0) or s._bulk_overshoot
	var digest: Dictionary = {}
	if not s._multi_run.is_empty() and int(s._multi_run.get("elapsed_seasons", 0)) >= 2:
		digest = _compile_seclusion_digest(s, Array(s._multi_run.get("digest_event_ids", [])))
	var out: Dictionary = {"ok": true, "code": "", "reason": "", "seasons_spent": 0, "events": [], "lines": [], "digest": digest}
	if cancel_sealing and s.player != null and s.player.sealing_job is Dictionary:
		out = _cancel_sealing_job_internal(s, "player_cancel")
		if not digest.is_empty():
			out["digest"] = digest
	s._multi_run = {}
	s._multi_stop_latched = false
	if replan and had_bulk_active and s._rating_batch != null and not s.life_over and s.ratings_on():
		s._rating_batch.cancel()
		s._rating_batch.finish()
		s._rating_batch = null
		s._bulk_end()
		s._start_ratings()
	else:
		s._bulk_end()
	return out
