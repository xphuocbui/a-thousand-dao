extends DaoTestSuite
## Integration suite for Stories 1.0 & 1.1 — Legacy SAVE_VERSION = 3 Compatibility (Active,
## Succession, One-Life Ended without w_observer_state) and Contradictory Detached Tuple Rejection
## Before Live Session Mutation (AC-OG-17).


func _strip_observer_state(payload: Dictionary) -> Dictionary:
	var copy: Dictionary = payload.duplicate(true)
	var db_d: Dictionary = copy.get("db", {}) as Dictionary
	var tables: Dictionary = db_d.get("tables", {}) as Dictionary
	var world_tbl: Dictionary = tables.get("world", {}) as Dictionary
	world_tbl.erase(GameSession.OBSERVER_STATE_RECORD_ID)
	tables["world"] = world_tbl
	db_d["tables"] = tables
	copy["db"] = db_d
	return copy


func test_legacy_v3_active_succession_and_one_life_ended_saves_load_cleanly() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false

	# 1. Legacy v3 Active save (no w_observer_state).
	var s_act: GameSession = TestFixtures.cached_session(
		7401,
		{"mode": "roll", "name": "Cũ Đang Chơi", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
		gd
	)
	var p_act: Dictionary = _strip_observer_state(s_act.to_dict())
	assert_eq(int(p_act.get("version", -1)), GameSession.SAVE_VERSION, "save version is 3")
	assert_false(Dictionary(Dictionary(p_act.db).tables.world).has(GameSession.OBSERVER_STATE_RECORD_ID))

	var r_act := GameSession.new(gd, llm, TestFixtures.tree())
	r_act.ratings_background = false
	var lr_act: Dictionary = r_act.load_dict(p_act)
	assert_true(bool(lr_act.get("ok", false)), "legacy v3 active save loads: %s" % str(lr_act.get("lines", [])))
	assert_eq(r_act.session_mode(), GameSession.MODE_MORTAL_PLAY)
	assert_false(r_act.is_observer_mode())
	assert_false(r_act.is_sandbox_mode())
	assert_false(bool(r_act.observer_state().get("sandbox_latched", true)))
	assert_eq(r_act.playthrough_status, KarmicRules.STATUS_ACTIVE)
	assert_true(r_act.player != null)
	assert_eq(Array(lr_act.get("warnings", [])).size(), 0, "zero migration warnings on active legacy v3 save")
	s_act.shutdown()
	r_act.shutdown()

	# 2. Legacy v3 Continue-mode Succession save (no w_observer_state).
	var s_suc: GameSession = TestFixtures.cached_session(
		7402,
		{"mode": "roll", "name": "Cũ Kế Thừa", "gender": "female", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_CONTINUE},
		gd
	)
	s_suc._end_life("Old age")
	assert_eq(s_suc.playthrough_status, KarmicRules.STATUS_SUCCESSION, "precondition: Continue death enters succession")
	var p_suc: Dictionary = _strip_observer_state(s_suc.to_dict())

	var r_suc := GameSession.new(gd, llm, TestFixtures.tree())
	r_suc.ratings_background = false
	var lr_suc: Dictionary = r_suc.load_dict(p_suc)
	assert_true(bool(lr_suc.get("ok", false)), "legacy v3 succession save loads: %s" % str(lr_suc.get("lines", [])))
	assert_eq(r_suc.session_mode(), GameSession.MODE_MORTAL_PLAY)
	assert_false(r_suc.is_observer_mode())
	assert_false(r_suc.is_sandbox_mode())
	assert_false(bool(r_suc.observer_state().get("sandbox_latched", true)))
	assert_eq(r_suc.playthrough_status, KarmicRules.STATUS_SUCCESSION)
	assert_true(r_suc.life_over)
	assert_eq(Array(lr_suc.get("warnings", [])).size(), 0, "zero migration warnings on succession legacy v3 save")
	s_suc.shutdown()
	r_suc.shutdown()

	# 3. Legacy v3 One-Life Ended save (no w_observer_state).
	var s_end: GameSession = TestFixtures.cached_session(
		7403,
		{"mode": "roll", "name": "Cũ Nhất Sinh", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
		gd
	)
	s_end._end_life("Slain in battle")
	assert_eq(s_end.playthrough_status, KarmicRules.STATUS_ENDED, "precondition: One-Life death enters ended")
	var p_end: Dictionary = _strip_observer_state(s_end.to_dict())

	var r_end := GameSession.new(gd, llm, TestFixtures.tree())
	r_end.ratings_background = false
	var lr_end: Dictionary = r_end.load_dict(p_end)
	assert_true(bool(lr_end.get("ok", false)), "legacy v3 One-Life ended save loads: %s" % str(lr_end.get("lines", [])))
	assert_eq(r_end.session_mode(), GameSession.MODE_MORTAL_PLAY)
	assert_false(r_end.is_observer_mode())
	assert_false(r_end.is_sandbox_mode())
	assert_false(bool(r_end.observer_state().get("sandbox_latched", true)))
	assert_eq(r_end.playthrough_status, KarmicRules.STATUS_ENDED)
	assert_true(r_end.life_over)
	assert_eq(Array(lr_end.get("warnings", [])).size(), 0, "zero migration warnings on ended legacy v3 save")
	s_end.shutdown()
	r_end.shutdown()


func test_contradictory_detached_tuples_rejected_before_mutating_live_session() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false

	# Live session that MUST remain 100% untouched across all failed loads.
	var live: GameSession = TestFixtures.cached_session(
		7404, {"mode": "roll", "name": "Phiên Sống", "gender": "male", "origin": "tan_tu"}, gd
	)
	var live_pid: String = live.player.id
	var live_year: int = live.year
	var live_season: int = live.season
	var live_rng: int = live.rng.state
	var live_digest: String = TestFixtures.state_digest(live)

	# Build base mortal and observer valid payloads to mutate into contradictory tuples.
	var mortal_base: Dictionary = live.to_dict()
	var obs_src := GameSession.new(gd, llm, TestFixtures.tree())
	obs_src.ratings_background = false
	assert_true(bool(obs_src.new_game_with_world(7405, {}, TestFixtures.cached_world(7405, gd), "observer").get("ok", false)))
	var obs_base: Dictionary = obs_src.to_dict()
	obs_src.shutdown()

	var bad_cases: Array = []

	# Case 1: OBSERVER_READONLY with non-empty player_id.
	var c1: Dictionary = obs_base.duplicate(true)
	c1["player_id"] = live_pid
	bad_cases.append({"label": "OBSERVER_READONLY + non-empty player_id", "payload": c1})

	# Case 2: POST_DEATH_OBSERVER with non-empty player_id.
	var c2: Dictionary = obs_base.duplicate(true)
	c2["player_id"] = live_pid
	(c2["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary)["session_mode"] = GameSession.MODE_POST_DEATH_OBSERVER
	bad_cases.append({"label": "POST_DEATH_OBSERVER + non-empty player_id", "payload": c2})

	# Case 3: OBSERVER_GOD with non-empty player_id.
	var c3: Dictionary = obs_base.duplicate(true)
	c3["player_id"] = live_pid
	var c3_obs: Dictionary = c3["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary
	c3_obs["session_mode"] = GameSession.MODE_OBSERVER_GOD
	c3_obs["sandbox_latched"] = true
	bad_cases.append({"label": "OBSERVER_GOD + non-empty player_id", "payload": c3})

	# Case 4: MORTAL_PLAY with empty player_id (absent w_observer_state).
	var c4: Dictionary = _strip_observer_state(mortal_base)
	c4["player_id"] = ""
	bad_cases.append({"label": "MORTAL_PLAY (absent w_observer_state) + empty player_id", "payload": c4})

	# Case 5: explicit MORTAL_PLAY with empty player_id.
	var c5: Dictionary = mortal_base.duplicate(true)
	c5["player_id"] = ""
	(c5["db"]["tables"]["world"] as Dictionary)[GameSession.OBSERVER_STATE_RECORD_ID] = {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_MORTAL_PLAY,
		"sandbox_latched": false,
	}
	bad_cases.append({"label": "explicit MORTAL_PLAY + empty player_id", "payload": c5})

	# Case 6: POSSESSED_SANDBOX with empty player_id.
	var c6: Dictionary = obs_base.duplicate(true)
	c6["player_id"] = ""
	var c6_obs: Dictionary = c6["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary
	c6_obs["session_mode"] = GameSession.MODE_POSSESSED_SANDBOX
	c6_obs["sandbox_latched"] = true
	bad_cases.append({"label": "POSSESSED_SANDBOX + empty player_id", "payload": c6})

	# Case 7: OBSERVER_GOD with sandbox_latched == false.
	var c7: Dictionary = obs_base.duplicate(true)
	var c7_obs: Dictionary = c7["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary
	c7_obs["session_mode"] = GameSession.MODE_OBSERVER_GOD
	c7_obs["sandbox_latched"] = false
	bad_cases.append({"label": "OBSERVER_GOD + sandbox_latched=false", "payload": c7})

	# Case 8: OBSERVER_READONLY with sandbox_latched == true.
	var c8: Dictionary = obs_base.duplicate(true)
	var c8_obs: Dictionary = c8["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary
	c8_obs["session_mode"] = GameSession.MODE_OBSERVER_READONLY
	c8_obs["sandbox_latched"] = true
	bad_cases.append({"label": "OBSERVER_READONLY + sandbox_latched=true", "payload": c8})

	# Case 9: MORTAL_PLAY with sandbox_latched == true.
	var c9: Dictionary = mortal_base.duplicate(true)
	(c9["db"]["tables"]["world"] as Dictionary)[GameSession.OBSERVER_STATE_RECORD_ID] = {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_MORTAL_PLAY,
		"sandbox_latched": true,
	}
	bad_cases.append({"label": "MORTAL_PLAY + sandbox_latched=true", "payload": c9})

	# Case 10: unrecognized session_mode.
	var c10: Dictionary = obs_base.duplicate(true)
	(c10["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary)["session_mode"] = "BOGUS_MODE"
	bad_cases.append({"label": "unrecognized session_mode", "payload": c10})

	# Case 11: unrecognized detached_origin.
	var c11: Dictionary = obs_base.duplicate(true)
	(c11["db"]["tables"]["world"][GameSession.OBSERVER_STATE_RECORD_ID] as Dictionary)["detached_origin"] = "teleport"
	bad_cases.append({"label": "unrecognized detached_origin", "payload": c11})

	for tc in bad_cases:
		var lbl: String = str((tc as Dictionary).label)
		var res: Dictionary = live.load_dict((tc as Dictionary).payload)
		assert_false(bool(res.get("ok", true)), "contradictory tuple rejected: %s" % lbl)
		assert_true(live.player != null and live.player.id == live_pid, "live.player untouched after rejecting %s" % lbl)
		assert_eq(live.year, live_year, "live.year untouched after rejecting %s" % lbl)
		assert_eq(live.season, live_season, "live.season untouched after rejecting %s" % lbl)
		assert_eq(live.session_mode(), GameSession.MODE_MORTAL_PLAY, "live.session_mode untouched after %s" % lbl)
		assert_eq(live.rng.state, live_rng, "live.rng untouched after rejecting %s" % lbl)
		assert_eq(TestFixtures.state_digest(live), live_digest, "live WorldDB untouched after rejecting %s" % lbl)

	live.shutdown()
