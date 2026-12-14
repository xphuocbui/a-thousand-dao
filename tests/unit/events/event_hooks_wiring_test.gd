extends DaoTestSuite
## FP-01 regression tests for Event Engine hook wiring:
## - on_talk from InteractionService._exec_greet starts authored multi-stage stories (90 stories) and respects pacing
## - re-tagged interaction templates live on on_talk and materialize cleanly
## - on_season_start obeys chance=0.25 pacing guardrail, queues with queue_only:true, and skips closed_door retreats
## - on_known_death fires for met/tied deceased NPCs (tied first, capped) and renders {other} on bound/none templates.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")


func _session(seed_v: int = 5101) -> GameSession:
	var s := track_session(cached_small_session(5101, {"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"}))
	s.seed_value = seed_v
	s.rng.seed = seed_v
	s.pending_event = {}
	_EventStore.set_queue(s.db, [])
	return s


func _find_or_spawn_cast(s: GameSession, cast_key: String, display_name: String) -> Dictionary:
	for p_v in s.db.all("people"):
		if p_v is Dictionary and str((p_v as Dictionary).get("cast_key", "")) == cast_key:
			var rec: Dictionary = p_v as Dictionary
			rec["alive"] = true
			rec["location_id"] = s.player.location_id
			rec["met_player"] = true
			rec["attitude"] = 20
			return rec
	var pid: String = s.builds.create_person(
		s.rng,
		{"realm_index": 1, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var rec_new: Dictionary = s.db.get_record("people", pid)
	rec_new["cast_key"] = cast_key
	rec_new["name"] = display_name
	rec_new["alive"] = true
	rec_new["met_player"] = true
	rec_new["attitude"] = 20
	return rec_new


func test_on_talk_greet_starts_cast_story_and_respects_season_guard() -> void:
	var s := _session(5101)
	var manh: Dictionary = _find_or_spawn_cast(s, "manh_da_vu", "Mạnh Dã Vũ")

	var r1: Dictionary = s.interact(str(manh.id), "greet")
	assert_true(bool(r1.get("ok", false)) and bool(r1.get("accepted", false)), "greet Mạnh Dã Vũ ok")
	assert_true(bool(r1.get("scene_started", false)), "FP-01: on_talk hook starts cast story on greet")
	assert_true(s.has_pending_event(), "cast story stage 0 activated as pending_event")
	assert_eq(str(s.pending_event.get("story_id", "")), "story_cast_manh_da_vu", "exact cast story started")
	assert_eq(str(s.pending_event.get("template_id", "")), "st_mdv_1", "stage 0 event materialized")
	var active: Array = _EventStore.active_stories(s.db, s.player.id, false)
	assert_true(
		active.any(func(st): return str(st.get("story_id", "")) == "story_cast_manh_da_vu"),
		"story_cast_manh_da_vu recorded as active story"
	)

	# Dismiss and greet again in the same season -> talk_scene_season guard prevents chaining another scene.
	s.pending_event = {}
	var r2: Dictionary = s.interact(str(manh.id), "greet")
	assert_true(bool(r2.get("ok", false)), "second greet ok")
	assert_false(bool(r2.get("scene_started", false)), "same-season greet does not chain another talk scene")
	s.shutdown()


func test_on_talk_retagged_interaction_templates_are_reachable() -> void:
	var s := _session(5102)
	var hooks_doc: Dictionary = s.gd.file("events_hooks")
	var interaction_count: int = 0
	var on_talk_count: int = 0
	for t_v in Array(hooks_doc.get("templates", [])):
		if not (t_v is Dictionary):
			continue
		var hk: String = str((t_v as Dictionary).get("hook", ""))
		if hk == "interaction":
			interaction_count += 1
		elif hk == "on_talk":
			on_talk_count += 1
	assert_eq(interaction_count, 0, "FP-01: 0 orphaned 'interaction' hook templates remain in events_hooks.json")
	assert_true(on_talk_count >= 43, "FP-01: on_talk has >= 43 templates after re-tagging (got %d)" % on_talk_count)

	var pid: String = s.builds.create_person(
		s.rng,
		{"realm_index": s.player.realm_index, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var npc: Dictionary = s.db.get_record("people", pid)
	npc["name"] = "Trần Hạo"
	npc["attitude"] = 20
	npc["met_player"] = true

	var hres: Dictionary = s.event_engine.raise_hook(
		"on_talk",
		s.player,
		s.sheet(),
		s.rng,
		s._event_extras({
			"other_id": pid,
			"npc_id": pid,
			"person_id": pid,
			"template_id": "ev_ov_r02",
			"chance_override": 1.0,
		})
	)
	assert_true(bool(hres.get("ok", false)) and bool(hres.get("fired", false)), "re-tagged ev_ov_r02 fires on on_talk")
	var ev: Dictionary = Dictionary(hres.get("event", {}))
	assert_eq(str(ev.get("template_id", "")), "ev_ov_r02", "exact re-tagged template materialized")
	assert_false(str(ev.get("title", "")).contains("{"), "title has no unreplaced placeholders")
	assert_false(str(ev.get("text", "")).contains("{"), "text has no unreplaced placeholders")
	s.shutdown()


func test_on_season_start_queues_with_pacing_guardrail_and_skips_closed_door() -> void:
	var s := _session(5103)
	var hcfg: Dictionary = Dictionary(Dictionary(s.gd.file("events_hooks").get("hooks", {})).get("on_season_start", {}))
	assert_near(float(hcfg.get("chance", 1.0)), 0.25, 1e-6, "FP-01: hooks.on_season_start.chance lowered to 0.25")

	# Normal season rollover queues on_season_start without setting pending_event mid-tick.
	s._pass_season("cultivate")
	assert_false(s.has_pending_event(), "FP-01: on_season_start uses queue_only:true and never blocks rollover")
	var q_norm: Array = _EventStore.get_queue(s.db)
	assert_true(
		q_norm.any(func(it): return str(it.get("kind", "")) == "hook" and str(it.get("hook_id", "")) == "on_season_start"),
		"FP-01: normal season rollover enqueues on_season_start hook"
	)

	# Closed-door retreat season suppresses on_season_start hook.
	s._pass_season("closed_door")
	var q_cd: Array = _EventStore.get_queue(s.db)
	assert_false(
		q_cd.any(func(it): return str(it.get("kind", "")) == "hook" and str(it.get("hook_id", "")) == "on_season_start"),
		"FP-01: closed_door season suppresses on_season_start hook"
	)

	# Across 100 distinct seasons, 0.25 pacing guardrail fires some seasons and never floods all 100.
	var probe_rng: RandomNumberGenerator = rng(51030)
	var hits: int = 0
	for i in 100:
		var hres: Dictionary = s.event_engine.raise_hook(
			"on_season_start",
			s.player,
			s.sheet(),
			probe_rng,
			s._event_extras({"year": 1300 + i, "season": i % 4})
		)
		if bool(hres.get("ok", false)) and bool(hres.get("fired", false)):
			hits += 1
	assert_true(hits > 0 and hits < 60, "FP-01: on_season_start chance=0.25 paces fire rate (hits=%d/100)" % hits)
	s.shutdown()


func test_on_known_death_enqueues_for_known_and_tied_npcs_and_renders_deceased_name() -> void:
	var s := _session(5104)
	var met_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var tied_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var stranger_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var met_rec: Dictionary = s.db.get_record("people", met_id)
	var tied_rec: Dictionary = s.db.get_record("people", tied_id)
	var stranger_rec: Dictionary = s.db.get_record("people", stranger_id)
	met_rec["name"] = "Chu Thanh Vân"
	tied_rec["name"] = "Lý Huyền Băng"
	stranger_rec["name"] = "Vô Danh Khách"
	s.meet(met_rec)
	s.meet(tied_rec)
	s.db.add("ties", {"a": s.player.id, "b": tied_id, "kind": "companion", "pin": {"companion": true}})

	var before: Dictionary = s._known_people_snapshot()
	assert_true(before.has(met_id), "snapshot captures met NPC")
	assert_true(before.has(tied_id), "snapshot captures tied NPC")
	assert_false(before.has(stranger_id), "snapshot excludes unmet stranger")

	# All three die -> tied NPC prioritized ahead of merely-met NPC; stranger ignored.
	met_rec["alive"] = false
	tied_rec["alive"] = false
	stranger_rec["alive"] = false
	var raised: Array = s._raise_known_death_hooks(before)
	assert_eq(raised.size(), 2, "FP-01: raises on_known_death for both known NPCs only")
	assert_eq(str(raised[0]), tied_id, "FP-01: tied NPC prioritized before merely-met NPC")
	assert_eq(str(raised[1]), met_id, "FP-01: met NPC queued second")
	assert_false(s.has_pending_event(), "FP-01: on_known_death uses queue_only:true")

	var drained: Dictionary = s.event_engine.drain_queue(
		s.player, s.sheet(), s.rng, s.year, s.season, s._event_extras({"chance_override": 1.0})
	)
	assert_false(drained.is_empty(), "FP-01: queued on_known_death drains into a normalized event")
	assert_eq(str(drained.get("hook", "")), "on_known_death", "drained event belongs to on_known_death hook")
	var combined: String = "%s | %s | %s" % [
		str(drained.get("title", "")),
		str(drained.get("text", "")),
		str(drained.get("log", "")),
	]
	assert_false(combined.contains("{"), "FP-01: zero unreplaced placeholders in drained mourning event: %s" % combined)
	s.shutdown()


func test_on_known_death_binds_deceased_in_bound_and_none_templates() -> void:
	var s := _session(5105)
	var dead_id: String = s.builds.create_person(
		s.rng, {"realm_index": 1, "stage": 0, "location_id": s.player.location_id, "is_beast": false}
	)
	var dead_rec: Dictionary = s.db.get_record("people", dead_id)
	dead_rec["name"] = "Thẩm Thanh Lan"
	dead_rec["alive"] = false

	# Bound-mode template (ev_hook_known_death_tidings) must bind deceased subject via subject_other_id.
	var r_bound: Dictionary = s.event_engine.raise_hook(
		"on_known_death",
		s.player,
		s.sheet(),
		s.rng,
		s._event_extras({
			"year": 1220,
			"season": 0,
			"other_id": dead_id,
			"npc_id": dead_id,
			"person_id": dead_id,
			"victim_id": dead_id,
			"subject_other_id": dead_id,
			"tie_kind": "companion",
			"template_id": "ev_hook_known_death_tidings",
			"chance_override": 1.0,
		})
	)
	assert_true(bool(r_bound.get("ok", false)) and bool(r_bound.get("fired", false)), "bound on_known_death template fires")
	var ev_b: Dictionary = Dictionary(r_bound.get("event", {}))
	assert_true(str(ev_b.get("log", "")).contains("Thẩm Thanh Lan"), "bound template renders deceased name in log")
	assert_false(str(ev_b.get("text", "")).contains("{"), "bound template text has no raw placeholders")

	# None-mode template (ev_a7h_29) must still render {other} as deceased subject via subject_other_id.
	var r_none: Dictionary = s.event_engine.raise_hook(
		"on_known_death",
		s.player,
		s.sheet(),
		s.rng,
		s._event_extras({
			"year": 1221,
			"season": 0,
			"other_id": dead_id,
			"npc_id": dead_id,
			"person_id": dead_id,
			"victim_id": dead_id,
			"subject_other_id": dead_id,
			"tie_kind": "met",
			"template_id": "ev_a7h_29",
			"chance_override": 1.0,
		})
	)
	assert_true(bool(r_none.get("ok", false)) and bool(r_none.get("fired", false)), "none-mode on_known_death template fires")
	var ev_n: Dictionary = Dictionary(r_none.get("event", {}))
	assert_true(str(ev_n.get("title", "")).contains("Thẩm Thanh Lan"), "none-mode template renders deceased name in title")
	assert_true(str(ev_n.get("log", "")).contains("Thẩm Thanh Lan"), "none-mode template renders deceased name in log")
	assert_false(str(ev_n.get("title", "")).contains("{"), "none-mode template title has no raw placeholders")
	s.shutdown()
