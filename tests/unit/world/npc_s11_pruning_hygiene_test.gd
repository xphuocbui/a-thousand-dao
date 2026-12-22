extends DaoTestSuite
## Unit tests for Story 3.0 — Persistent `w_npc_arcs` + `actor_claims` Reservation Context
## and S11 `npc_agency` Pruning Hygiene (`ADR-0017` Decisions 5.1, 6.1, 6.3).

const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")


static func _npc(pid: String, alive: bool = true, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Cultivator " + pid,
		"alive": alive,
		"gender": "male",
		"is_beast": false,
		"is_player": false,
		"realm_index": 0,
		"stage": 1,
		"age": 30.0,
		"location_id": "l1",
		"attitude": 0,
		"met_player": false,
		"power": 50.0,
		"thien_phu": {"khi_van": 50},
		"linh_can": {"elements": {"kim": 40}, "variants": {}},
		"heavy_payload": [1, 2, 3, 4],
	}
	if not alive and not extra.has("death_year"):
		rec["death_year"] = 1200
		rec["death_cause"] = "old_age"
	for k in extra:
		rec[k] = extra[k]
	return rec


func test_dead_tier2_with_routine_npc_agency_events_compacts_normally_in_s11() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_player", true, {"is_player": true}))
	db.put("people", _npc("p_dead_routine_1", false, {"death_year": 1200}))
	db.put("people", _npc("p_dead_routine_2", false, {"death_year": 1200}))
	db.put("people", _npc("p_dead_divine_ag", false, {"death_year": 1200}))
	db.put("people", _npc("p_dead_tiered_ag", false, {"death_year": 1200}))
	db.put("people", _npc("p_dead_id_ag", false, {"death_year": 1200}))

	# Routine Tier-2 npc_agency events (without data.tier / data.id / divine: true) must NOT exempt compaction.
	db.log_event(1198, 0, "npc_agency", "Routine intent.", ["p_dead_routine_1"], ["l1"], [], {"goal": "seek_herb"})
	db.log_event(1199, 1, "npc_agency", "Routine travel.", ["p_dead_routine_1"], ["l1"], [], {})
	# Empty sentinel strings must also NOT exempt routine npc_agency events.
	db.log_event(1198, 2, "npc_agency", "Empty sentinels.", ["p_dead_routine_2"], ["l1"], [], {"tier": "", "id": ""})

	# Non-routine npc_agency events (divine: true / truthy tier / truthy id) DO exempt compaction.
	db.log_event(1198, 0, "npc_agency", "Divine agency.", ["p_dead_divine_ag"], ["l1"], [], {"divine": true})
	db.log_event(1198, 0, "npc_agency", "Chronicle tier.", ["p_dead_tiered_ag"], ["l1"], [], {"tier": "major"})
	db.log_event(1198, 0, "npc_agency", "Authored id.", ["p_dead_id_ag"], ["l1"], [], {"id": "c_authored_1"})

	assert_false(
		_Pruning._has_chronicle_or_biography_event(db, "p_dead_routine_1", "p_player"),
		"routine npc_agency events must NOT count as chronicle or biography events"
	)
	assert_false(
		_Pruning._has_chronicle_or_biography_event(db, "p_dead_routine_2", "p_player"),
		"empty tier/id sentinels on npc_agency events must NOT count as chronicle or biography events"
	)
	assert_true(
		_Pruning._has_chronicle_or_biography_event(db, "p_dead_divine_ag", "p_player"),
		"divine: true npc_agency event stays protected"
	)
	assert_true(
		_Pruning._has_chronicle_or_biography_event(db, "p_dead_tiered_ag", "p_player"),
		"truthy data.tier npc_agency event stays protected"
	)
	assert_true(
		_Pruning._has_chronicle_or_biography_event(db, "p_dead_id_ag", "p_player"),
		"truthy data.id npc_agency event stays protected"
	)

	var compacted: int = _Pruning.compact_dead_strangers(db, 1220, "p_player", 10, {}, [], {})
	assert_eq(compacted, 2, "both dead Tier-2 NPCs with routine npc_agency events compact normally")
	assert_true(bool(db.get_record("people", "p_dead_routine_1").get("compacted", false)), "routine_1 compacted")
	assert_false(db.get_record("people", "p_dead_routine_1").has("heavy_payload"), "routine_1 stripped to stub")
	assert_true(bool(db.get_record("people", "p_dead_routine_2").get("compacted", false)), "routine_2 compacted")
	assert_false(bool(db.get_record("people", "p_dead_divine_ag").get("compacted", false)), "divine_ag preserved")
	assert_false(bool(db.get_record("people", "p_dead_tiered_ag").get("compacted", false)), "tiered_ag preserved")
	assert_false(bool(db.get_record("people", "p_dead_id_ag").get("compacted", false)), "id_ag preserved")


func test_routine_npc_agency_events_prune_past_10y_ignoring_cast_protected_met_and_attitude() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_prior", true, {"prior_player": true, "met_list": ["p_met_by_prior"]}))
	db.put("people", _npc("p_cast_fixed", true, {"cast_key": "cast_hero", "fixed": true}))
	db.put("people", _npc("p_met_by_prior", true))
	db.put("people", _npc("p_flagged", true))
	db.put("people", _npc("p_met_att", true, {"met_player": true, "attitude": 50}))
	db.put("people", _npc("p_plain", true))

	db.put("world", {"id": "w_meta", "prior_player_ids": ["p_prior"]})
	db.put("event_flags", {"id": "f_1", "scope_id": "p_flagged", "flag": "saw_omen"})

	var cur_year: int = 1220
	# 11 years old (year 1209) — strictly older than npc_agency_keep_years = 10, well under news_keep_years = 50.
	var ev_cast_old: String = db.log_event(1209, 0, "npc_agency", "Cast travel.", ["p_cast_fixed"], [], [], {"goal": "wander"})
	var ev_met_list_old: String = db.log_event(1209, 1, "npc_agency", "Met-list travel.", ["p_met_by_prior"], [], [], {})
	var ev_flagged_old: String = db.log_event(1209, 2, "npc_agency", "Flagged travel.", ["p_flagged"], [], [], {})
	var ev_met_att_old: String = db.log_event(1209, 3, "npc_agency", "Met/attitude travel.", ["p_met_att"], [], [], {})

	# Recent routine npc_agency events (<= 9 years old and boundary 10 years old) must NOT be pruned yet.
	var ev_age_9: String = db.log_event(1211, 0, "npc_agency", "9y agency.", ["p_plain"], [], [], {})
	var ev_age_10: String = db.log_event(1210, 0, "npc_agency", "10y agency.", ["p_plain"], [], [], {})

	# Ordinary 11-year-old non-news event must NOT be pruned when news_keep_years = 50.
	var ev_duel_11y: String = db.log_event(1209, 0, "tick_duel", "11y duel.", ["p_plain"], [], [], {"news": false})

	var pruned: int = _Pruning.prune_old_events(
		db,
		cur_year,
		"",
		50,
		{"p_met_by_prior": true},
		[{"other_id": "p_flagged"}],
		{"p_cast_fixed": true, "p_met_att": true},
		{},
		10
	)
	assert_eq(pruned, 4, "all 4 routine 11-year-old npc_agency events pruned despite cast/fixed/protected/met/attitude")
	assert_false(db.has_record("events", ev_cast_old), "cast_key/fixed old npc_agency pruned")
	assert_false(db.has_record("events", ev_met_list_old), "met_list protected_entities old npc_agency pruned")
	assert_false(db.has_record("events", ev_flagged_old), "event_flags protected_entities old npc_agency pruned")
	assert_false(db.has_record("events", ev_met_att_old), "met_player/attitude=50 old npc_agency pruned")
	assert_false(db.has_events("p_cast_fixed"), "event index tombstones cleaned after pruning")

	assert_true(db.has_record("events", ev_age_9), "9-year-old routine npc_agency event NOT pruned")
	assert_true(db.has_record("events", ev_age_10), "10-year-old boundary routine npc_agency event NOT pruned")
	assert_true(db.has_record("events", ev_duel_11y), "11-year-old ordinary event kept under news_keep_years = 50")


func test_old_npc_agency_events_retained_for_tie_cause_active_arc_divine_player_and_watched() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_player", true, {"is_player": true}))
	db.put("people", _npc("p_prior", true, {"prior_player": true}))
	db.put("people", _npc("p_watched", true, {"observer_watched": true}))
	db.put("people", _npc("p_a", true))
	db.put("people", _npc("p_b", true))

	# All events logged 15 years ago (year 1205, cur_year = 1220, npc_agency_keep_years = 10).
	var ev_tie: String = db.log_event(1205, 0, "npc_agency", "Tie cause agency.", ["p_a", "p_b"], [], [], {})
	var ev_arc_id: String = db.log_event(1205, 0, "npc_agency", "Active arc by arc_id.", ["p_a"], [], [], {"arc_id": "arc_live_1"})
	var ev_arc_list: String = db.log_event(1205, 0, "npc_agency", "Active arc by event_ids.", ["p_a"], [], [], {})
	var ev_arc_cause: String = db.log_event(1205, 0, "npc_agency", "Active arc by cause_ref.", ["p_a"], [], [], {})
	var ev_divine: String = db.log_event(1205, 0, "npc_agency", "Divine agency.", ["p_a"], [], [], {"divine": true})
	var ev_player: String = db.log_event(1205, 0, "npc_agency", "Player agency.", ["p_player", "p_a"], [], [], {})
	var ev_prior: String = db.log_event(1205, 0, "npc_agency", "Prior player agency.", ["p_prior"], [], [], {})
	var ev_watched: String = db.log_event(1205, 0, "npc_agency", "Watched agency.", ["p_watched"], [], [], {})
	# Control: event tied only to a closed arc (NOT in w_npc_arcs.active) MUST prune.
	var ev_closed_arc: String = db.log_event(1205, 0, "npc_agency", "Closed arc agency.", ["p_a"], [], [], {"arc_id": "arc_closed_9"})

	db.add("ties", {
		"a": "p_a",
		"b": "p_b",
		"pin": {},
		"feud": {},
		"debt": {},
		"soft": {"kind": "rival", "s": 40.0, "set": 4800, "cause": {"kind": "agency", "event": ev_tie}},
	})

	var arcs: Dictionary = db.ensure_npc_arcs()
	arcs["active"] = [
		{
			"arc_id": "arc_live_1",
			"family": "rival_duel",
			"stage": 1,
			"state": "STAGE_ACTIVE",
			"cause_ref": ev_arc_cause,
			"event_ids": [ev_arc_list],
		},
	]
	arcs["recent_closed_ids"] = ["arc_closed_9"]
	db.put("world", arcs)

	var pruned: int = _Pruning.prune_old_events(db, 1220, "p_player", 50, {}, [], {}, {}, 10)
	assert_eq(pruned, 2, "closed-arc and watched-only old npc_agency events are both pruned from live events")
	assert_false(db.has_record("events", ev_closed_arc), "closed-arc old npc_agency event pruned")
	assert_false(db.has_record("events", ev_watched), "observer_watched participant old npc_agency pruned from live events (P0 isolation)")

	var obs_arch: Array = Array(db.peek_record("world", "w_observer_state").get("archived_events", []))
	assert_eq(obs_arch.size(), 1, "watched expired event snapshotted into w_observer_state.archived_events")
	assert_eq(str((obs_arch[0] as Dictionary).get("id", "")), ev_watched, "archived snapshot matches pruned watched event id")

	assert_true(db.has_record("events", ev_tie), "tie_cause old npc_agency retained")
	assert_true(db.has_record("events", ev_arc_id), "active arc_id old npc_agency retained")
	assert_true(db.has_record("events", ev_arc_list), "active arc event_ids old npc_agency retained")
	assert_true(db.has_record("events", ev_arc_cause), "active arc cause_ref old npc_agency retained")
	assert_true(db.has_record("events", ev_divine), "data.divine == true old npc_agency retained")
	assert_true(db.has_record("events", ev_player), "is_player participant old npc_agency retained")
	assert_true(db.has_record("events", ev_prior), "prior_player participant old npc_agency retained")


func test_divine_touched_ledger_milestone_and_divine_events_survive_s11_compaction() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_divine_touched", false, {"death_year": 1200, "divine_touched": true}))
	db.put("people", _npc("p_ledger_ms", false, {"death_year": 1200, "has_ledger_or_biography_milestone": true}))
	db.put("people", _npc("p_divine_ev_holder", false, {"death_year": 1200}))
	db.put("people", _npc("p_unprotected_ctrl", false, {"death_year": 1200}))

	var ev_divine_flag: String = db.log_event(1195, 0, "npc_agency", "Touched by heaven.", ["p_divine_ev_holder"], [], [], {"divine": true})
	var ev_divine_type: String = db.log_event(1195, 0, "divine_intervention", "Heavenly decree.", ["p_divine_touched"], [], [], {"op": "bless"})
	var ev_ctrl_old: String = db.log_event(1195, 0, "npc_agency", "Ordinary walk.", ["p_unprotected_ctrl"], [], [], {})

	var s11_ctx: Dictionary = {}
	var compacted: int = _Pruning.compact_dead_strangers(db, 1280, "", 10, {}, [], {}, s11_ctx)
	var pruned: int = _Pruning.prune_old_events(db, 1280, "", 50, {}, [], {}, s11_ctx, 10)

	assert_eq(compacted, 1, "only unprotected control stranger compacted")
	assert_true(bool(db.get_record("people", "p_unprotected_ctrl").get("compacted", false)), "control stranger compacted")
	assert_false(bool(db.get_record("people", "p_divine_touched").get("compacted", false)), "divine_touched stays intact")
	assert_true(db.get_record("people", "p_divine_touched").has("heavy_payload"), "divine_touched retains full fields")
	assert_false(bool(db.get_record("people", "p_ledger_ms").get("compacted", false)), "has_ledger_or_biography_milestone stays intact")
	assert_true(db.get_record("people", "p_ledger_ms").has("heavy_payload"), "ledger_ms retains full fields")
	assert_false(bool(db.get_record("people", "p_divine_ev_holder").get("compacted", false)), "divine: true event holder stays intact")

	assert_eq(pruned, 1, "only control old npc_agency event pruned")
	assert_false(db.has_record("events", ev_ctrl_old), "control old npc_agency pruned")
	assert_true(db.has_record("events", ev_divine_flag), "divine: true event stays intact")
	assert_true(db.has_record("events", ev_divine_type), "divine_intervention event stays intact")


func test_world_db_ensure_npc_arcs_schema_legacy_preservation_and_cache_evictor_hook() -> void:
	var db := WorldDB.new()
	assert_true(db.npc_arcs().is_empty(), "absent w_npc_arcs returns empty dict on read-only peek")
	var rec: Dictionary = db.ensure_npc_arcs_record()
	assert_eq(str(rec.get("id", "")), "w_npc_arcs")
	assert_eq(int(rec.get("next_arc_seq", -1)), 1)
	assert_eq(int(rec.get("season_admitted", -1)), 0)
	assert_eq(int(rec.get("season_admitted_season", 0)), -1)
	assert_true(rec.get("active", null) is Array and (rec["active"] as Array).is_empty())
	assert_true(rec.get("recent_closed_ids", null) is Array and (rec["recent_closed_ids"] as Array).is_empty())
	assert_true(rec.get("actor_claims", null) is Dictionary and (rec["actor_claims"] as Dictionary).is_empty())

	# Legacy / JSON-loaded partial w_npc_arcs with float ints and missing fields preserves existing data.
	var legacy_dump: Dictionary = db.to_dict(true)
	legacy_dump["tables"]["world"]["w_npc_arcs"] = {
		"id": "w_npc_arcs",
		"next_arc_seq": 14.0,
		"season_admitted": 3.0,
		"active": [{"arc_id": "arc_12", "family": "relic_hunt"}],
		"actor_claims": {
			"p1": {"owner": "arc", "ref_id": "arc_12", "until_season": 4812.0},
		},
		"legacy_extra": "keep_me",
	}
	var loaded: WorldDB = WorldDB.from_dict(legacy_dump, true, false)
	var norm: Dictionary = loaded.ensure_npc_arcs()
	assert_eq(norm["next_arc_seq"], 14, "existing next_arc_seq preserved and coerced to int")
	assert_eq(typeof(norm["next_arc_seq"]), TYPE_INT)
	assert_eq(norm["season_admitted"], 3, "existing season_admitted preserved and coerced to int")
	assert_eq(norm["season_admitted_season"], -1, "missing season_admitted_season defaulted to -1")
	assert_eq(Array(norm["active"]).size(), 1, "existing active array preserved")
	assert_true(norm["recent_closed_ids"] is Array, "missing recent_closed_ids initialized to []")
	assert_eq(typeof((norm["actor_claims"]["p1"] as Dictionary)["until_season"]), TYPE_INT, "claim until_season coerced to int")
	assert_eq(str(norm.get("legacy_extra", "")), "keep_me", "extra fields preserved")

	# Verify WorldDB.register_cache_evictor hook works cleanly for Wave 3B engines.
	var evicted_ids: Array[int] = []
	var evictor_key := &"__test_wave3a_evictor__"
	WorldDB.register_cache_evictor(evictor_key, func(db_id: int) -> void: evicted_ids.append(db_id))
	WorldDB.evict_all_caches(db.get_instance_id())
	WorldDB.unregister_cache_evictor(evictor_key)
	assert_true(evicted_ids.has(db.get_instance_id()), "registered cache evictor invoked with db_id")


func test_actor_claims_atomic_reservation_stale_cleanup_release_and_tick_hook() -> void:
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Test Hub", "density": 1.0})
	db.put("people", _npc("p_player", true, {"is_player": true}))
	db.put("people", _npc("p_dead", false, {"death_year": 1200}))
	db.put("people", _npc("p1", true))
	db.put("people", _npc("p2", true))
	db.put("people", _npc("p3", true))
	db.put("people", _npc("p4", true))

	var now_s: int = 4800

	# Invalid owner / empty ref / expired until_season rejected atomically with zero claims.
	assert_false(WorldTicker.try_claim_actors(db, ["p1"], "invalid_owner", "r1", 4805, now_s), "invalid owner rejected")
	assert_false(WorldTicker.try_claim_actors(db, ["p1"], "arc", "", 4805, now_s), "empty ref_id rejected")
	assert_false(WorldTicker.try_claim_actors(db, ["p1"], "arc", "r1", 4799, now_s), "already-expired claim rejected")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", now_s), "p1 unclaimed after rejected attempts")

	# Claim p1 & p2 atomically under ("cast_life", "cl_1") until 4804.
	assert_true(
		WorldTicker.try_claim_actors(db, ["p1", "p2"], "cast_life", "cl_1", 4804, now_s),
		"atomic 2-actor reservation succeeds"
	)
	assert_true(WorldTicker.is_actor_claimed(db, "p1", now_s), "p1 claimed")
	assert_true(WorldTicker.is_actor_claimed(db, "p2", now_s), "p2 claimed")
	assert_false(
		WorldTicker.is_actor_claimed(db, "p1", now_s, "cast_life", "cl_1"),
		"is_actor_claimed ignores matching (owner, ref_id)"
	)
	assert_true(
		WorldTicker.is_actor_claimed(db, "p1", now_s, "cast_life", "cl_other"),
		"is_actor_claimed does NOT ignore different ref_id under same owner"
	)

	# Atomic failure when 1 of 2 actors is already claimed -> ZERO partial claims on p3!
	assert_false(
		WorldTicker.try_claim_actors(db, ["p3", "p2"], "arc", "arc_1", 4806, now_s),
		"fails atomically when second actor is already claimed"
	)
	assert_false(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 NOT partially claimed on conflict")

	# Atomic failure when 1 of 2 actors is dead -> ZERO partial claims on p3!
	assert_false(
		WorldTicker.try_claim_actors(db, ["p3", "p_dead"], "scripted", "ev_1", 4806, now_s),
		"fails atomically when second actor is dead"
	)
	assert_false(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 NOT partially claimed on dead actor")

	# Atomic failure when 1 of 2 actors is is_player == true -> ZERO partial claims on p3!
	assert_false(
		WorldTicker.try_claim_actors(db, ["p3", "p_player"], "evergreen", "eg_1", 4806, now_s),
		"fails atomically when second actor is player"
	)
	assert_false(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 NOT partially claimed on player actor")

	# Atomic failure when 1 of 2 actors is missing -> ZERO partial claims on p3!
	assert_false(
		WorldTicker.try_claim_actors(db, ["p3", "p_missing"], "arc", "arc_2", 4806, now_s),
		"fails atomically when second actor is missing"
	)
	assert_false(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 NOT partially claimed on missing actor")

	# Same (owner, ref_id) can renew and expand atomically to include p3.
	assert_true(
		WorldTicker.try_claim_actors(db, ["p1", "p3"], "cast_life", "cl_1", 4806, now_s),
		"same owner+ref_id can renew existing claim and add p3 atomically"
	)
	assert_true(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 now claimed by cast_life:cl_1")

	# Separate claim on p4 under ("arc", "arc_keep") until 4810.
	assert_true(WorldTicker.try_claim_actors(db, ["p4"], "arc", "arc_keep", 4810, now_s), "p4 claimed by arc_keep")

	# release_actor_claims releases only matching (owner, ref_id).
	var rel_n: int = WorldTicker.release_actor_claims(db, "cast_life", "cl_1")
	assert_eq(rel_n, 3, "released all 3 cast_life:cl_1 actors (p1, p2, p3)")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", now_s), "p1 released")
	assert_false(WorldTicker.is_actor_claimed(db, "p2", now_s), "p2 released")
	assert_false(WorldTicker.is_actor_claimed(db, "p3", now_s), "p3 released")
	assert_true(WorldTicker.is_actor_claimed(db, "p4", now_s), "unrelated arc:arc_keep claim untouched")

	# Inject stale/dead/player/missing claims and verify cleanup_stale_actor_claims removes exactly them.
	var arcs: Dictionary = WorldTicker.ensure_npc_arcs(db)
	var claims: Dictionary = arcs["actor_claims"] as Dictionary
	claims["p1"] = {"owner": "scripted", "ref_id": "s_expired", "until_season": 4804}
	claims["p2"] = {"owner": "evergreen", "ref_id": "eg_boundary", "until_season": 4805}
	claims["p_dead"] = {"owner": "arc", "ref_id": "arc_dead", "until_season": 4820}
	claims["p_player"] = {"owner": "arc", "ref_id": "arc_pl", "until_season": 4820}
	claims["p_ghost"] = {"owner": "arc", "ref_id": "arc_ghost", "until_season": 4820}
	arcs["actor_claims"] = claims
	db.put("world", arcs)

	var cleaned: int = WorldTicker.cleanup_stale_actor_claims(db, 4805)
	assert_eq(cleaned, 4, "cleaned expired p1, dead p_dead, player p_player, and missing p_ghost")
	var remaining: Dictionary = db.npc_arcs().get("actor_claims", {}) as Dictionary
	assert_false(remaining.has("p1"), "expired claim removed")
	assert_false(remaining.has("p_dead"), "dead actor claim removed")
	assert_false(remaining.has("p_player"), "player actor claim removed")
	assert_false(remaining.has("p_ghost"), "missing actor claim removed")
	assert_true(remaining.has("p2"), "boundary until_season == abs_season claim preserved")
	assert_true(remaining.has("p4"), "future until_season > abs_season claim preserved")

	# End-to-end WorldTicker.tick() integration: runs stale claim cleanup pre-S8, sets tick_claims_ctx,
	# and invokes Spring S11 prune_old_events with npc_agency_keep_years = 10 default.
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 10)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var tick_year: int = 1220
	var tick_abs: int = MapChange.abs_season(tick_year, 0, gd)
	assert_true(spy == 4, "default seasons_per_year is 4")

	# Re-seed one expired claim and one old 11-year routine npc_agency event before Spring tick.
	var arcs_pre: Dictionary = WorldTicker.ensure_npc_arcs(db)
	(arcs_pre["actor_claims"] as Dictionary)["p3"] = {
		"owner": "arc", "ref_id": "arc_pre_expired", "until_season": tick_abs - 1
	}
	(arcs_pre["actor_claims"] as Dictionary)["p4"] = {
		"owner": "arc", "ref_id": "arc_active_tick", "until_season": tick_abs + 4
	}
	db.put("world", arcs_pre)
	var ev_old_ag_tick: String = db.log_event(tick_year - 11, 0, "npc_agency", "Old tick agency.", ["p1"], [], [], {})
	var ev_new_ag_tick: String = db.log_event(tick_year - 9, 0, "npc_agency", "Recent tick agency.", ["p1"], [], [], {})

	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	ticker.tick(rng(3011), tick_year, 0)

	var ctx: Dictionary = ticker.tick_claims_ctx()
	assert_eq(int(ctx.get("abs_season", -1)), tick_abs, "tick_claims_ctx tracks current abs_season")
	assert_true(int(ctx.get("cleaned_stale", 0)) >= 1, "tick pre-S8 cleaned expired actor claims")
	assert_false((db.npc_arcs().get("actor_claims", {}) as Dictionary).has("p3"), "expired claim removed during tick")
	assert_true((db.npc_arcs().get("actor_claims", {}) as Dictionary).has("p4"), "active claim retained during tick")
	assert_false(db.has_record("events", ev_old_ag_tick), "Spring S11 tick pruned 11y routine npc_agency event")
	assert_true(db.has_record("events", ev_new_ag_tick), "Spring S11 tick retained 9y routine npc_agency event")


func test_watched_and_memorial_fast_prune_arc_coloc_and_death_events_retained_past_10y() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_watched", true, {"observer_watched": true}))
	db.put("people", _npc("p_memorial", false, {"death_year": 1205}))
	db.put("people", _npc("p_stranger", true))
	db.put("world", {
		"id": "w_observer_state",
		"watchlist_npcs": [{"pid": "p_watched", "tier": 2}],
		"memorials": [{"pid": "p_memorial", "death_year": 1205}],
	})

	var event_types: Array[String] = [
		"arc_climax",
		"arc_resolved",
		"coloc_duel",
		"npc_agency_death",
		"arc_seeded",
		"arc_stage",
	]
	var watched_eids: Dictionary = {}
	var memorial_eids: Dictionary = {}
	var stranger_eids: Dictionary = {}

	# Log identical 15-year-old events (year 1205, cur_year = 1220, > npc_agency_keep_years = 10)
	# across all 6 fast-prune event types for watched, memorial, and unwatched stranger cultivators.
	for i in event_types.size():
		var etype: String = event_types[i]
		watched_eids[etype] = db.log_event(1205, i % 4, etype, "Watched %s." % etype, ["p_watched"], ["l1"], [], {})
		memorial_eids[etype] = db.log_event(1205, i % 4, etype, "Memorial %s." % etype, ["p_memorial"], ["l1"], [], {})
		stranger_eids[etype] = db.log_event(1205, i % 4, etype, "Stranger %s." % etype, ["p_stranger"], ["l1"], [], {})

	# Also verify actor-data-key lookup (`data.lead_a`) retains an old arc_climax event for a watched lead.
	var ev_data_key_watched: String = db.log_event(
		1205, 0, "arc_climax", "Watched data-key arc climax.", [], ["l1"], [], {"lead_a": "p_watched"}
	)

	var pruned: int = _Pruning.prune_old_events(db, 1220, "", 50, {}, [], {}, {}, 10)
	assert_eq(pruned, event_types.size() * 3 + 1, "all expired watched, memorial, and stranger events pruned from live events (P0 isolation)")
	assert_false(
		db.has_record("events", ev_data_key_watched),
		"old arc_climax referencing observer_watched via data.lead_a is pruned from live events"
	)

	var arch_list: Array = Array(db.peek_record("world", "w_observer_state").get("archived_events", []))
	var arch_ids: Dictionary = {}
	for raw_a in arch_list:
		if raw_a is Dictionary:
			arch_ids[str((raw_a as Dictionary).get("id", ""))] = true
	assert_true(arch_ids.has(ev_data_key_watched), "watched data.lead_a event archived into w_observer_state.archived_events")

	for etype in event_types:
		assert_false(
			db.has_record("events", str(watched_eids[etype])),
			"observer_watched old %s event pruned from live events past npc_agency_keep_years" % etype
		)
		assert_false(
			db.has_record("events", str(memorial_eids[etype])),
			"memorial cultivator old %s event pruned from live events past npc_agency_keep_years" % etype
		)
		assert_true(
			arch_ids.has(str(watched_eids[etype])),
			"observer_watched old %s event archived into w_observer_state.archived_events" % etype
		)
		assert_true(
			arch_ids.has(str(memorial_eids[etype])),
			"memorial cultivator old %s event archived into w_observer_state.archived_events" % etype
		)
		assert_false(
			arch_ids.has(str(stranger_eids[etype])),
			"unwatched stranger old %s event NOT archived into w_observer_state" % etype
		)
		assert_false(
			db.has_record("events", str(stranger_eids[etype])),
			"unwatched stranger old %s event pruned past npc_agency_keep_years" % etype
		)
	assert_false(db.has_events("p_stranger"), "unwatched stranger event index cleaned after fast-prune")


## Regression (P0-2): C++ vs GDScript pruning parity for `sect_feud`, `sect_pact`,
## `sect_treaty_signed`, and `sect_war_battle` expiring news events.
func test_sect_news_pruning_native_gdscript_parity() -> void:
	var sect_types: PackedStringArray = ["sect_feud", "sect_pact", "sect_treaty_signed", "sect_war_battle"]
	var results := {}
	for mode in ["native", "gdscript"]:
		WorldSimBackend.force_gdscript = (mode == "gdscript")
		var db := WorldDB.new()
		db.put("sects", {"id": "s1", "name": "Thanh Vân Tông", "status": "active"})
		db.put("sects", {"id": "s2", "name": "Huyền Kiếm Môn", "status": "active"})
		var old_eids: Array[String] = []
		var fresh_eids: Array[String] = []
		for et in sect_types:
			old_eids.append(db.log_event(1200, 0, et, "", [], [], [], {"news": true, "s1": "s1", "s2": "s2"}))
			fresh_eids.append(db.log_event(1228, 0, et, "", [], [], [], {"news": true, "s1": "s1", "s2": "s2"}))
		var pruned: int = _Pruning.prune_old_events(db, 1230, "", 10, {}, [], {}, {}, 10)
		var kept_old: int = 0
		for oe in old_eids:
			if db.has_record("events", oe):
				kept_old += 1
		var kept_fresh: int = 0
		for fe in fresh_eids:
			if db.has_record("events", fe):
				kept_fresh += 1
		results[mode] = {"pruned": pruned, "kept_old": kept_old, "kept_fresh": kept_fresh}
	WorldSimBackend.force_gdscript = false
	assert_eq(int(results["native"]["pruned"]), 4, "native prunes all 4 expired sect news types")
	assert_eq(int(results["gdscript"]["pruned"]), 4, "gdscript prunes all 4 expired sect news types")
	assert_eq(int(results["native"]["kept_old"]), 0, "native leaves 0 expired sect news events")
	assert_eq(int(results["gdscript"]["kept_old"]), 0, "gdscript leaves 0 expired sect news events")
	assert_eq(int(results["native"]["kept_fresh"]), 4, "native keeps all 4 fresh sect news events")
	assert_eq(int(results["gdscript"]["kept_fresh"]), 4, "gdscript keeps all 4 fresh sect news events")


func test_stub_keep_keys_preserves_sect_breakthrough_and_dead_cast_compaction() -> void:
	var db := WorldDB.new()
	db.put("people", _npc("p_player", true, {"is_player": true}))
	# Dead stranger with ever_joined_sect & breakthrough_ages must now compact while preserving both fields on stub!
	db.put("people", _npc("p_dead_sect_bt", false, {
		"death_year": 1200,
		"born_year": 1140,
		"realm": "Trúc Cơ",
		"ever_joined_sect": true,
		"breakthrough_ages": {"1": 28, "2": 52},
	}))
	# Durable milestones (player_milestones, hoa_than_root_tier > 0, has_ledger_or_biography_milestone) STILL exempt!
	db.put("people", _npc("p_dead_hoa_than", false, {"death_year": 1200, "hoa_than_root_tier": 2}))
	db.put("people", _npc("p_dead_player_ms", false, {"death_year": 1200, "player_milestones": {"met_sect": true}}))
	db.put("people", _npc("p_dead_ledger_ms", false, {"death_year": 1200, "has_ledger_or_biography_milestone": true}))
	# Dead cast: < 40y stays full, >= 40y unwatched compacts preserving cast_id/cast_key/realm/born_year/death_year,
	# >= 40y watched/memorial stays full!
	db.put("people", _npc("p_cast_recent", false, {"death_year": 1225, "cast_id": "cast_recent_1", "cast_key": "cast_recent_1"}))
	db.put("people", _npc("p_cast_old", false, {
		"death_year": 1200,
		"born_year": 1100,
		"realm": "Kết Đan",
		"cast_id": "cast_old_1",
		"cast_key": "cast_old_1",
		"ever_joined_sect": true,
		"breakthrough_ages": {"1": 25, "2": 60},
	}))
	db.put("people", _npc("p_cast_watched", false, {
		"death_year": 1200,
		"cast_id": "cast_watched_1",
		"cast_key": "cast_watched_1",
		"observer_watched": true,
	}))

	# Year 1250: p_dead_sect_bt is 50y dead (>10) -> stranger stubbed (count=1).
	# Dead cast > 20y (p_cast_old, p_cast_recent, p_cast_watched) are cast-slimmed (cast_compacted=true,
	# compacted=false, heavy combat/AI blobs stripped, identity/chronicle preserved; P1-2 watch-invariant).
	var compacted: int = _Pruning.compact_dead_strangers(db, 1250, "p_player", 10, {}, [], {})
	assert_eq(compacted, 1, "compacts dead stranger with sect/breakthrough_ages (cast slimmed separately via cast_compacted)")

	var stub_bt: Dictionary = db.get_record("people", "p_dead_sect_bt")
	assert_true(bool(stub_bt.get("compacted", false)), "dead stranger with ever_joined_sect & breakthrough_ages compacted")
	assert_false(stub_bt.has("heavy_payload"), "heavy_payload stripped from compacted stub")
	assert_true(bool(stub_bt.get("ever_joined_sect", false)), "_STUB_KEEP_KEYS preserves ever_joined_sect")
	assert_eq(stub_bt.get("breakthrough_ages", {}), {"1": 28, "2": 52}, "_STUB_KEEP_KEYS preserves breakthrough_ages")
	assert_eq(int(stub_bt.get("born_year", -1)), 1140, "_STUB_KEEP_KEYS preserves born_year")
	assert_eq(int(stub_bt.get("death_year", -1)), 1200, "_STUB_KEEP_KEYS preserves death_year")
	assert_eq(str(stub_bt.get("realm", "")), "Trúc Cơ", "_STUB_KEEP_KEYS preserves realm")

	var stub_cast: Dictionary = db.get_record("people", "p_cast_old")
	assert_false(bool(stub_cast.get("compacted", false)), "dead cast uses cast_compacted, not stranger compacted")
	assert_true(bool(stub_cast.get("cast_compacted", false)), "dead cast > 20y cast-slimmed")
	assert_false(stub_cast.has("thien_phu"), "thien_phu stripped from cast-slimmed record")
	assert_false(stub_cast.has("linh_can"), "linh_can stripped from cast-slimmed record")
	assert_false(stub_cast.has("power"), "power stripped from cast-slimmed record")
	assert_eq(str(stub_cast.get("cast_id", "")), "cast_old_1", "cast-slimmed record preserves cast_id")
	assert_eq(str(stub_cast.get("cast_key", "")), "cast_old_1", "cast-slimmed record preserves cast_key")
	assert_true(bool(stub_cast.get("ever_joined_sect", false)), "cast-slimmed record preserves ever_joined_sect")
	assert_eq(stub_cast.get("breakthrough_ages", {}), {"1": 25, "2": 60}, "cast-slimmed record preserves breakthrough_ages")
	assert_eq(str(stub_cast.get("realm", "")), "Kết Đan", "cast-slimmed record preserves realm")

	assert_false(bool(db.get_record("people", "p_dead_hoa_than").get("compacted", false)), "hoa_than_root_tier > 0 stays uncompacted")
	assert_false(bool(db.get_record("people", "p_dead_player_ms").get("compacted", false)), "player_milestones stays uncompacted")
	assert_false(bool(db.get_record("people", "p_dead_ledger_ms").get("compacted", false)), "has_ledger_or_biography_milestone stays uncompacted")
	assert_false(bool(db.get_record("people", "p_cast_recent").get("compacted", false)), "dead cast not stranger-compacted")
	assert_false(bool(db.get_record("people", "p_cast_watched").get("compacted", false)), "watched dead cast not stranger-compacted")


func test_estate_sink_and_s11_item_compaction_preserve_all_exemptions_and_money_ledger() -> void:
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Thanh Hà", "density": 1.0})
	db.put("people", _npc("p_player", true, {"is_player": true, "linh_thach": 500.0}))
	db.put("people", _npc("p_watched", true, {"observer_watched": true, "linh_thach": 300.0}))
	db.put("people", _npc("p_heir", true, {"linh_thach": 200.0}))
	db.put("people", _npc("p_dying", false, {
		"death_year": 1220,
		"linh_thach": 0.0,
		"equipped": ["i_eq_low", "i_eq_mid", "i_eq_high"],
		"equip_slots": {"i_eq_low": "weapon", "i_eq_mid": "armor", "i_eq_high": "extra"},
	}))
	db.put("people", _npc("p_hoarder", true, {
		"linh_thach": 400.0,
		"equipped": ["i_h_eq"],
		"equip_slots": {"i_h_eq": "weapon"},
	}))
	db.put("people", _npc("p_cast_hoarder", true, {
		"cast_key": "cast_elder",
		"linh_thach": 400.0,
		"equipped": ["i_cast_eq"],
		"equip_slots": {"i_cast_eq": "weapon"},
	}))

	# Seed active arc referencing i_arc_ref via dest_ref_id.
	var arcs: Dictionary = db.ensure_npc_arcs()
	arcs["active"] = [{"arc_id": "arc_relic_1", "family": "relic_hunt", "dest_ref_id": "i_arc_ref"}]
	db.put("world", arcs)

	# Open MoneyLedger baseline before estate sink & S11 compaction.
	var ledger := MoneyLedger.new(db, null)
	ledger.open_season()

	# --- Part A: Dying NPC with surplus T0/1 starter gear + EVERY exempted item ---
	db.put("items", {"id": "i_eq_low", "kind": "artifact", "base": "sword", "tier": 0, "grade": 0, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_eq_mid", "kind": "artifact", "base": "armor", "tier": 1, "grade": 1, "value": 50, "owner_id": "p_dying"})
	db.put("items", {"id": "i_eq_high", "kind": "artifact", "base": "blade", "tier": 1, "grade": 1, "value": 90, "owner_id": "p_dying"})
	db.put("items", {"id": "i_uneq_1", "kind": "artifact", "base": "ring", "tier": 0, "grade": 0, "value": 20, "owner_id": "p_dying"})
	db.put("items", {"id": "i_uneq_2", "kind": "artifact", "base": "ring", "tier": 1, "grade": 0, "value": 30, "owner_id": "p_dying"})
	db.put("items", {"id": "i_bound_cp", "kind": "cong_phap", "tech_id": "t_start", "tier": 0, "bound": true, "value": 15, "owner_id": "p_dying"})

	# Exempted items on p_dying (EVERY ONE MUST SURVIVE!).
	db.put("items", {"id": "i_ex_consigned", "kind": "artifact", "base": "sword", "tier": 0, "consigned": true, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_talisman", "kind": "talisman", "tier": 0, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_pill", "kind": "pill", "tier": 0, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_t2", "kind": "artifact", "base": "sword", "tier": 2, "grade": 2, "value": 200, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_unique", "kind": "artifact", "base": "sword", "tier": 0, "unique": true, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_legendary", "kind": "artifact", "base": "sword", "tier": 0, "legendary": true, "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_ex_prov", "kind": "artifact", "base": "sword", "tier": 0, "provenance": [{"year": 1190, "kind": "forged"}], "value": 10, "owner_id": "p_dying"})
	db.put("items", {"id": "i_arc_ref", "kind": "artifact", "base": "sword", "tier": 0, "value": 10, "owner_id": "p_dying"})

	# Protected custody owners (claim:* and vault:*).
	db.put("items", {"id": "i_claim_stock", "kind": "artifact", "base": "sword", "tier": 0, "lost": true, "lost_since": 1180, "owner_id": "claim:l1:p_heir"})
	db.put("items", {"id": "i_vault_stock", "kind": "artifact", "base": "sword", "tier": 0, "lost": true, "lost_since": 1180, "owner_id": "vault:l1"})

	var moved: Array = db.items_on_death("p_dying", "l1", "", "p_heir")
	assert_true(moved.has("i_eq_high"), "top-1 equipped T0/1 artifact transferred to heir")
	assert_true(moved.has("i_eq_mid"), "top-2 equipped T0/1 artifact transferred to heir")
	assert_true(moved.has("i_eq_low"), "Rule 14: living heir inherits all unbound items from dead owner")
	assert_true(moved.has("i_uneq_1"), "Rule 14: living heir inherits unequipped T0 artifact")
	assert_true(moved.has("i_uneq_2"), "Rule 14: living heir inherits unequipped T1 artifact")
	assert_true(db.has_record("items", "i_bound_cp"), "Rule 14: bound item never destroyed on death")
	assert_eq(str(db.get_record("items", "i_bound_cp").get("owner_id", "")), "l1", "Rule 14: bound item becomes Lost at death place")

	for ex_id in ["i_ex_consigned", "i_ex_talisman", "i_ex_pill", "i_ex_t2", "i_ex_unique", "i_ex_legendary", "i_ex_prov", "i_arc_ref"]:
		assert_true(db.has_record("items", ex_id), "exempted item '%s' preserved on death" % ex_id)
		assert_eq(str(db.get_record("items", ex_id).get("owner_id", "")), "p_heir", "exempted item '%s' transferred to heir" % ex_id)

	# --- Part B: S11 lost map-place clutter & over-cap living NPC inventory trimming ---
	db.put("items", {"id": "i_lost_old_art", "kind": "artifact", "base": "sword", "tier": 1, "lost": true, "lost_since": 1205, "owner_id": "l1"})
	db.put("items", {"id": "i_lost_old_bound_cp", "kind": "cong_phap", "tech_id": "t_old", "tier": 0, "bound": true, "lost": true, "lost_since": 1205, "owner_id": "l1"})
	db.put("items", {"id": "i_lost_recent", "kind": "artifact", "base": "sword", "tier": 0, "lost": true, "lost_since": 1215, "owner_id": "l1"})
	db.put("items", {"id": "i_lost_old_t2", "kind": "artifact", "base": "sword", "tier": 2, "lost": true, "lost_since": 1200, "owner_id": "l1"})
	db.put("items", {"id": "i_lost_old_tal", "kind": "talisman", "tier": 0, "lost": true, "lost_since": 1200, "owner_id": "l1"})

	# Over-cap living hoarder (26 items: 1 equipped + 1 T2 + 1 pill + 23 unequipped T0/1 starter gear).
	db.put("items", {"id": "i_h_eq", "kind": "artifact", "base": "sword", "tier": 0, "value": 5, "owner_id": "p_hoarder"})
	db.put("items", {"id": "i_h_t2", "kind": "artifact", "base": "sword", "tier": 2, "value": 200, "owner_id": "p_hoarder"})
	db.put("items", {"id": "i_h_pill", "kind": "pill", "tier": 0, "value": 5, "owner_id": "p_hoarder"})
	for k in range(20):
		db.put("items", {"id": "i_h_junk_%02d" % k, "kind": "artifact", "base": "ring", "tier": 0, "value": 10 + k, "owner_id": "p_hoarder"})
	for k in range(3):
		db.put("items", {"id": "i_h_bcp_%d" % k, "kind": "cong_phap", "tech_id": "t_%d" % k, "tier": 0, "bound": true, "value": 10, "owner_id": "p_hoarder"})

	# Living canon cast keeps own equipped gear even when over cap.
	db.put("items", {"id": "i_cast_eq", "kind": "artifact", "base": "sword", "tier": 0, "value": 1, "owner_id": "p_cast_hoarder"})
	for k in range(22):
		db.put("items", {"id": "i_cast_junk_%02d" % k, "kind": "artifact", "base": "ring", "tier": 0, "value": 10 + k, "owner_id": "p_cast_hoarder"})

	# Player & watched NPC over 20 items are NEVER trimmed by S11!
	for k in range(23):
		db.put("items", {"id": "i_pl_art_%02d" % k, "kind": "artifact", "base": "ring", "tier": 0, "value": 5, "owner_id": "p_player"})
		db.put("items", {"id": "i_w_art_%02d" % k, "kind": "artifact", "base": "ring", "tier": 0, "value": 5, "owner_id": "p_watched"})

	var pruned_items: int = _Pruning.compact_lost_and_hoarded_items(db, 1220, "p_player", 10, 20)
	assert_eq(pruned_items, 2 + 6 + 3, "purged 2 old lost items + 6 hoarder excess + 3 cast hoarder excess")

	assert_false(db.has_record("items", "i_lost_old_art"), "lost >10y T1 artifact purged")
	assert_false(db.has_record("items", "i_lost_old_bound_cp"), "lost >10y bound T0 cong_phap purged")
	assert_true(db.has_record("items", "i_lost_recent"), "lost <=10y artifact retained")
	assert_true(db.has_record("items", "i_lost_old_t2"), "lost >10y T2 artifact preserved")
	assert_true(db.has_record("items", "i_lost_old_tal"), "lost >10y talisman preserved")
	assert_true(db.has_record("items", "i_claim_stock"), "claim:* stock preserved")
	assert_true(db.has_record("items", "i_vault_stock"), "vault:* stock preserved")

	assert_eq(db.items_of("p_hoarder").size(), 20, "over-cap living NPC trimmed cleanly to 20")
	assert_true(db.has_record("items", "i_h_eq"), "living NPC equipped gear preserved")
	assert_true(db.has_record("items", "i_h_t2"), "living NPC T2 artifact preserved")
	assert_true(db.has_record("items", "i_h_pill"), "living NPC pill preserved")
	assert_eq(db.items_of("p_cast_hoarder").size(), 20, "over-cap living cast trimmed surplus unequipped junk to 20")
	assert_true(db.has_record("items", "i_cast_eq"), "living cast own equipped gear preserved")
	assert_eq(db.items_of("p_player").size(), 23, "player inventory untouched")
	assert_eq(db.items_of("p_watched").size(), 23, "watched NPC inventory untouched")

	var chk: Dictionary = ledger.season_check()
	assert_true(absf(float(chk.get("gap", 0.0))) < 1e-6, "MoneyLedger |gap| < 1e-6 after estate sink & S11 compaction")


func test_tech_pool_deduplicates_serialized_json_and_roundtrips_without_aliasing() -> void:
	var db := WorldDB.new()
	var shared_gen_def := {
		"tech_id": "gen_9001",
		"name": "Thanh Phong Quyết",
		"tier": 1,
		"tech_kind": "main",
		"names": ["moc", "thuy"],
		"layers": 6,
		"bonuses": [{"stat": "attack", "value": 12.5}, {"stat": "speed", "value": 8.0}],
		"passives": null,
		"abilities": [{"ability_id": "wind_slash", "unlock_layer": 1}],
		"seal_clusters": [],
		"origin": "generated",
	}
	var shared_auth_def := {
		"tech_id": "auth_sword_01",
		"name": "Thái Hư Kiếm Kinh",
		"tier": 2,
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 9,
		"bonuses": [{"stat": "attack", "value": 24.0}, {"stat": "crit", "value": 6.5}],
		"passives": [{"id": "sword_heart", "value": 1.5}],
		"abilities": [{"ability_id": "void_blade", "unlock_layer": 1}],
		"seal_clusters": ["cluster_kim"],
		"origin": "authored",
	}
	var unique_def := {
		"tech_id": "gen_unique_only",
		"name": "Độc Môn Tâm Pháp",
		"tier": 0,
		"tech_kind": "aux",
		"names": ["hoa"],
		"layers": 3,
		"bonuses": [{"stat": "defense", "value": 4.0}],
		"passives": null,
		"abilities": [],
		"seal_clusters": [],
		"origin": "generated",
	}

	for i in range(16):
		var pid: String = "p%d" % (i + 1)
		var techs: Dictionary = {
			"gen_9001": {"def": shared_gen_def.duplicate(true), "layer": 2, "mastery": 15.5, "seal_seasons": 0},
			"auth_sword_01": {"def": shared_auth_def.duplicate(true), "layer": 3, "mastery": 40.0, "seal_seasons": 1},
		}
		if i == 0:
			techs["gen_unique_only"] = {"def": unique_def.duplicate(true), "layer": 1, "mastery": 0.0, "seal_seasons": 0}
		db.put("people", _npc(pid, true, {"techniques": techs}))
		# Matching cong_phap manual items (with tier_name & empty effects[] on authored manual).
		db.put("items", {
			"id": "i_gen_%d" % (i + 1),
			"kind": "cong_phap",
			"owner_id": pid,
			"value": 60,
			"tier_name": "Linh Phẩm",
			"tech_id": "gen_9001",
			"name": "Thanh Phong Quyết",
			"tier": 1,
			"tech_kind": "main",
			"names": ["moc", "thuy"],
			"layers": 6,
			"bonuses": [{"stat": "attack", "value": 12.5}, {"stat": "speed", "value": 8.0}],
			"abilities": [{"ability_id": "wind_slash", "unlock_layer": 1}],
			"seal_clusters": [],
			"origin": "generated",
		})
		db.put("items", {
			"id": "i_auth_%d" % (i + 1),
			"kind": "cong_phap",
			"owner_id": pid,
			"value": 320,
			"tier_name": "Địa Phẩm",
			"tech_id": "auth_sword_01",
			"name": "Thái Hư Kiếm Kinh",
			"tier": 2,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 9,
			"bonuses": [{"stat": "attack", "value": 24.0}, {"stat": "crit", "value": 6.5}],
			"passives": [{"id": "sword_heart", "value": 1.5}],
			"effects": [],
			"abilities": [{"ability_id": "void_blade", "unlock_layer": 1}],
			"seal_clusters": ["cluster_kim"],
			"origin": "authored",
		})

	# Verify live WorldDB.to_dict(true) emits the V3 _tech_defs schema cleanly and consistently.
	var v3_doc_nocopy: Dictionary = db.to_dict(false)
	var v3_doc_copy: Dictionary = db.to_dict(true)
	assert_true(v3_doc_copy.has("_tech_defs") and not v3_doc_copy.has("_tech_pool"), "WorldDB.to_dict emits V3 _tech_defs schema")
	assert_eq(
		JSON.stringify(v3_doc_nocopy, "", true, true),
		JSON.stringify(v3_doc_copy, "", true, true),
		"to_dict(false) and to_dict(true) produce byte-identical V3 JSON"
	)

	# Compute unpooled baseline JSON size from live tables directly (before pooling),
	# then exercise legacy _tech_pool packing/expansion directly via WorldDB._build_tech_pool_serialized.
	var pack_pool_doc := func(w: WorldDB, copy_tables: bool) -> Dictionary:
		var packed: Dictionary = WorldDB._build_tech_pool_serialized(w._tables, copy_tables)
		return {"tables": packed["tables"], "next_id": w._next_id.duplicate() if copy_tables else w._next_id, "_tech_pool": packed["pool"]}
	var unpooled_json: String = JSON.stringify({"tables": db._tables, "next_id": db._next_id}, "", true, true)
	var pooled_dict_nocopy: Dictionary = pack_pool_doc.call(db, false)
	var pooled_dict_copy: Dictionary = pack_pool_doc.call(db, true)
	var pooled_json_nocopy: String = JSON.stringify(pooled_dict_nocopy, "", true, true)
	var pooled_json_copy: String = JSON.stringify(pooled_dict_copy, "", true, true)

	assert_eq(pooled_json_nocopy, pooled_json_copy, "_build_tech_pool_serialized(false) and (true) produce byte-identical JSON")
	assert_true(pooled_dict_copy.has("_tech_pool"), "pooled doc emits _tech_pool")
	var pool: Array = pooled_dict_copy["_tech_pool"] as Array
	assert_eq(pool.size(), 2, "both generated+manual and authored+manual collapse into exact 2 shared pool entries")
	assert_true(
		pooled_json_copy.length() < int(float(unpooled_json.length()) * 0.65),
		"pooled JSON is >35%% smaller than unpooled JSON (%d vs %d bytes)" % [pooled_json_copy.length(), unpooled_json.length()]
	)

	# Verify live in-memory WorldDB was NOT mutated by nocopy pooling or to_dict(false).
	var live_p1_def: Dictionary = db.get_record("people", "p1")["techniques"]["gen_9001"]["def"] as Dictionary
	assert_false(live_p1_def.has("_tref"), "nocopy pooling never mutates live person technique def")
	assert_eq(str(live_p1_def.get("name", "")), "Thanh Phong Quyết", "live person def intact")
	var live_item1: Dictionary = db.get_record("items", "i_gen_1")
	assert_false(live_item1.has("_tref"), "nocopy pooling never mutates live cong_phap item")
	assert_eq(str(live_item1.get("name", "")), "Thanh Phong Quyết", "live cong_phap item intact")

	# Direct _expand_tech_pool roundtrip (before V3 _CONG_PHAP_EMPTY_ARRS hydration) is 100% byte-identical
	# and never adds a spurious `passives` key to `i_gen_1`.
	var direct_exp_db := WorldDB.new()
	direct_exp_db._tables = (pooled_dict_copy["tables"] as Dictionary).duplicate(true)
	direct_exp_db._next_id = (pooled_dict_copy["next_id"] as Dictionary).duplicate(true)
	assert_eq(WorldDB._expand_tech_pool(direct_exp_db, pool), "", "direct _expand_tech_pool succeeds")
	assert_eq(
		JSON.stringify(pack_pool_doc.call(direct_exp_db, true), "", true, true),
		pooled_json_copy,
		"direct _expand_tech_pool roundtrip re-serializes byte-identically via _build_tech_pool_serialized"
	)
	assert_false(
		direct_exp_db.get_record("items", "i_gen_1").has("passives"),
		"direct _expand_tech_pool does not add spurious passives key to generated manual item"
	)

	# Full WorldDB.from_dict roundtrip via Dictionary and JSON wire format (restores V3 _CONG_PHAP_EMPTY_ARRS `passives: []`).
	var dict_reloaded: WorldDB = WorldDB.from_dict(pooled_dict_copy, true, false)
	var dict_reloaded_json_1: String = JSON.stringify(pack_pool_doc.call(dict_reloaded, true), "", true, true)
	var dict_reloaded_2: WorldDB = WorldDB.from_dict(pack_pool_doc.call(dict_reloaded, true), true, false)
	assert_eq(
		JSON.stringify(pack_pool_doc.call(dict_reloaded_2, true), "", true, true),
		dict_reloaded_json_1,
		"dict-reloaded WorldDB roundtrip re-serializes byte-identically via _build_tech_pool_serialized"
	)
	var parsed: Dictionary = JSON.parse_string(pooled_json_copy) as Dictionary
	var reloaded: WorldDB = WorldDB.from_dict(parsed, false, false)
	var reloaded_json_1: String = JSON.stringify(pack_pool_doc.call(reloaded, true), "", true, true)
	var reloaded_2: WorldDB = WorldDB.from_dict(JSON.parse_string(reloaded_json_1) as Dictionary, false, false)
	assert_eq(
		JSON.stringify(pack_pool_doc.call(reloaded_2, true), "", true, true),
		reloaded_json_1,
		"JSON wire roundtrip re-serializes byte-identically via _build_tech_pool_serialized"
	)
	var reloaded_unpooled_json: String = JSON.stringify({"tables": reloaded._tables, "next_id": reloaded._next_id}, "", true, true)
	assert_true(
		reloaded.get_record("people", "p1")["techniques"]["gen_9001"]["def"].has("passives"),
		"person def preserves passives: null key across roundtrip"
	)
	assert_eq(
		reloaded.get_record("people", "p1")["techniques"]["gen_9001"]["def"]["passives"],
		null,
		"person def passives remains null"
	)
	assert_eq(
		reloaded.get_record("items", "i_gen_1").get("passives", null),
		[],
		"V3 cong_phap hydration fills missing passives array as empty []"
	)
	assert_true(
		reloaded.get_record("items", "i_auth_1").has("effects"),
		"authored manual item preserves empty effects array"
	)
	assert_eq(
		str(reloaded.get_record("people", "p1")["techniques"]["gen_unique_only"]["def"]["name"]),
		"Độc Môn Tâm Pháp",
		"singleton technique preserved intact"
	)
	assert_true(reloaded_unpooled_json.length() > pooled_json_copy.length(), "hydrated runtime records are full dicts")

	# Zero shared-mutable-dict aliasing check!
	var r_p1_def: Dictionary = reloaded.get_record("people", "p1")["techniques"]["gen_9001"]["def"] as Dictionary
	var r_p2_def: Dictionary = reloaded.get_record("people", "p2")["techniques"]["gen_9001"]["def"] as Dictionary
	var r_item1: Dictionary = reloaded.get_record("items", "i_gen_1")
	r_p1_def["name"] = "MUTATED_NAME"
	((r_p1_def["bonuses"] as Array)[0] as Dictionary)["value"] = 999.0
	assert_eq(str(r_p2_def["name"]), "Thanh Phong Quyết", "mutating p1 def does not alias p2 def")
	assert_eq(float(((r_p2_def["bonuses"] as Array)[0] as Dictionary)["value"]), 12.5, "mutating p1 nested bonuses does not alias p2")
	assert_eq(str(r_item1["name"]), "Thanh Phong Quyết", "mutating p1 def does not alias manual item")
	assert_eq(float(((r_item1["bonuses"] as Array)[0] as Dictionary)["value"]), 12.5, "mutating p1 nested bonuses does not alias manual item")

	# Legacy v3 payload without _tech_pool loads identically.
	var legacy_payload: Dictionary = JSON.parse_string(unpooled_json) as Dictionary
	assert_false(legacy_payload.has("_tech_pool"), "legacy payload has no _tech_pool")
	var legacy_db: WorldDB = WorldDB.from_dict(legacy_payload, true, false)
	assert_eq(
		str(legacy_db.get_record("people", "p1")["techniques"]["gen_9001"]["def"]["name"]),
		"Thanh Phong Quyết",
		"legacy payload without _tech_pool loads cleanly"
	)
