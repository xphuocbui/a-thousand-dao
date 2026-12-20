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
