extends DaoTestSuite
## Unit suite for Story 1.1 — Detached Observer Start & Detach Pre-Mutation Blocker Refusals
## (AC-OG-01, AC-OG-04).


func test_new_game_observer_initializes_detached_readonly_and_steps_4_seasons_winter_to_spring() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false

	# Invoke new_game(..., "observer") with prebuilt cached world to test the canonical observer branch.
	var res: Dictionary = s.new_game(7201, {}, TestFixtures.cached_world(7201, gd), "observer")
	assert_true(bool(res.get("ok", false)), "new_game(..., 'observer') succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY, "session_mode is OBSERVER_READONLY")
	assert_true(s.is_observer_mode(), "is_observer_mode() == true")
	assert_false(s.is_sandbox_mode(), "is_sandbox_mode() == false")
	assert_true(s.player == null, "player == null on observer start")
	assert_true(s.ticker.player == null, "ticker.player == null on observer start")
	assert_true(s.knowledge == null, "knowledge == null on observer start")
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER, "playthrough_status == 'observer'")
	assert_false(s.life_over, "life_over == false")
	assert_eq(str(s.pending_blocker().get("kind", "")), "none")

	var obs_st: Dictionary = s.observer_state()
	assert_eq(str(obs_st.get("detached_origin", "")), "start", "detached_origin == 'start'")
	assert_false(bool(obs_st.get("sandbox_latched", true)), "sandbox_latched == false")
	assert_eq(
		int(Dictionary(obs_st.get("rating_cursor", {})).get("observer_rating_anchor", -1)),
		s.season_index(),
		"observer_rating_anchor initialized to starting season_index"
	)

	# Verify zero mortal player character was rolled into WorldDB.
	for p in s.db.all("people"):
		assert_false(bool((p as Dictionary).get("is_player", false)), "no is_player record created on observer start")

	# Step 4 full seasons across Spring(0) -> Summer(1) -> Autumn(2) -> Winter(3) -> Spring(0, year + 1).
	var start_year: int = s.year
	var start_season: int = s.season
	var saw_winter_to_spring: bool = false
	for i in range(4):
		var prev_s: int = s.season
		var prev_y: int = s.year
		var step_res: Dictionary = s.observer_step("1x")
		assert_true(bool(step_res.get("ok", false)), "observer_step %d succeeds" % i)
		assert_eq(str(step_res.get("session_mode", "")), GameSession.MODE_OBSERVER_READONLY)
		assert_eq(str(step_res.get("playthrough_status", "")), "observer")
		assert_true(s.player == null, "player stays null after season %d" % i)
		if prev_s == 3 and s.season == 0 and s.year == prev_y + 1:
			saw_winter_to_spring = true
	assert_true(saw_winter_to_spring, "4-season stepping crossed Winter -> Spring cleanly")
	assert_eq(s.year, start_year + 1, "advanced exactly 1 full year")
	assert_eq(s.season, start_season, "returned to starting season index")
	s.shutdown()


func test_detach_to_observer_refused_pre_mutation_on_every_pending_blocker_and_multi_action() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		7202, {"mode": "roll", "name": "Chặn Rời Xác", "gender": "male", "origin": "tan_tu"}, gd
	)
	var npc_id: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)):
			npc_id = str(p.id)
			break
	var wids: PackedStringArray = DaoWay.way_ids(s.gd)
	assert_true(npc_id != "" and not wids.is_empty(), "precondition: world has NPC and Dao Way")

	# 1. Pending Event blocker.
	s.pending_event = {"id": "ev_block_detach", "title": "Pending Event", "choices": []}
	_assert_detach_refused_cleanly(s, "event")
	s.pending_event = {}

	# 2. Pending Mercy blocker.
	s.pending_mercy = {"target_id": npc_id, "title": "Pending Mercy"}
	_assert_detach_refused_cleanly(s, "mercy")
	s.pending_mercy = {}

	# 3. Pending Perk Pick blocker.
	s.pending_perk_offer = ["dummy_perk_id"]
	s.pending_perk_context = "Birth"
	_assert_detach_refused_cleanly(s, "perk_pick")
	s.pending_perk_offer = []
	s.pending_perk_context = ""

	# 4. Pending Way Glimpse blocker.
	s.pending_way_glimpse = {"realm": 1, "offer": [str(wids[0])], "source_event": "Glimpse"}
	_assert_detach_refused_cleanly(s, "way_glimpse")
	s.pending_way_glimpse = {}

	# 5. Life Over blocker.
	s.life_over = true
	_assert_detach_refused_cleanly(s, "life_over")
	s.life_over = false

	# 6. Active multi-action blocker.
	s._multi_run = {"kind": "cultivate", "remaining": 3}
	_assert_detach_refused_cleanly(s, "multi_action_active")
	s._multi_run = {}

	# 7. Unclaimed pending_tribulation_reward blocker.
	s.pending_tribulation_reward = {"step_id": "test_step", "reward_kind": "artifact"}
	_assert_detach_refused_cleanly(s, "pending_tribulation_reward")
	s.pending_tribulation_reward = {}

	# After clearing all blockers, detach succeeds cleanly.
	var ok_res: Dictionary = s.detach_to_observer()
	assert_true(bool(ok_res.get("ok", false)), "detach_to_observer succeeds once all blockers are cleared")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY)
	assert_true(s.player == null)
	s.shutdown()


func _assert_detach_refused_cleanly(s: GameSession, expected_reason: String) -> void:
	var pid_before: String = s.player.id
	var lt_before: int = s.player.linh_thach
	var rev_before: int = s.state_revision
	var rng_before: int = s.rng.state
	# Snapshot WorldDB directly without calling s.to_dict(), because to_dict() passively releases transient _multi_run.
	var db_before: String = JSON.stringify(s.db.to_dict(false), "", false, true)

	var r: Dictionary = s.detach_to_observer()
	assert_false(bool(r.get("ok", true)), "detach_to_observer refused for %s" % expected_reason)
	assert_eq(str(r.get("reason", "")), expected_reason, "detach refusal reports reason '%s'" % expected_reason)
	assert_true(s.player != null and s.player.id == pid_before, "player remained bound after %s refusal" % expected_reason)
	if s.player != null:
		assert_eq(s.player.linh_thach, lt_before, "player purse untouched after %s refusal" % expected_reason)
	assert_eq(s.session_mode(), GameSession.MODE_MORTAL_PLAY, "session_mode remained MORTAL_PLAY after %s refusal" % expected_reason)
	assert_eq(s.state_revision, rev_before, "state_revision unchanged after %s refusal" % expected_reason)
	assert_eq(s.rng.state, rng_before, "rng unchanged after %s refusal" % expected_reason)
	assert_eq(JSON.stringify(s.db.to_dict(false), "", false, true), db_before, "WorldDB byte-identical after %s refusal" % expected_reason)
