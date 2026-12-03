extends DaoTestSuite
## Regression tests for GameSession NOTIFICATION_PREDELETE teardown guard
## (production/qa/bugs/2026-11-23-session-test-shutdown-crash.md).
##
## Verifies that dropping a GameSession without calling shutdown() cleanly cancels
## and joins active background rating batches (both rating_workers == 0 native
## std::thread batches and rating_workers > 0 RatingWorkerPool subprocesses), and
## that explicit shutdown() followed by drop/NOTIFICATION_PREDELETE is idempotent.

const BUDGET := 1200
const WORLDGEN_BUDGET := 80

static var _gd_native: GameData
static var _gd_workers: GameData


static func _make_isolated_gd(rating_workers: int) -> GameData:
	var gd := GameData.load_from("res://assets/data")
	gd.world_gen().people.world_cultivators = 80
	gd.world_gen().people.world_cultivators_min = 0
	var rk: Dictionary = gd.file("combat_rankings")
	rk["enabled"] = true
	rk["season_fight_budget"] = BUDGET
	rk["worldgen_fight_budget"] = WORLDGEN_BUDGET
	var wk: Dictionary = gd.file(RatingService.WORKERS_FILE)
	wk["rating_workers"] = rating_workers
	wk["rating_worker_timeout"] = 30.0
	return gd


static func _rated_native_gd() -> GameData:
	if _gd_native == null:
		_gd_native = _make_isolated_gd(0)
	return _gd_native


static func _rated_workers_gd() -> GameData:
	if _gd_workers == null:
		_gd_workers = _make_isolated_gd(2)
	return _gd_workers


func _fresh_session(gd: GameData, seed_v: int, background: bool = true) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = background
	var res: Dictionary = s.new_game(seed_v, {"mode": "roll", "name": "Hủy An Toàn", "gender": "male", "origin": "tan_tu"})
	assert_true(bool(res.get("ok", false)), "new_game succeeds")
	return s


func test_drop_after_new_game_with_background_ratings_without_shutdown() -> void:
	var s: GameSession = _fresh_session(_rated_native_gd(), 8101, true)
	var batch: SeasonBatch = s._rating_batch
	assert_true(batch != null, "new_game with ratings_background=true planned and started a SeasonBatch")
	var session_ref: WeakRef = weakref(s)

	# Drop GameSession immediately without calling shutdown().
	s = null

	assert_true(session_ref.get_ref() == null, "GameSession freed immediately on drop (no ref cycle)")
	assert_true(batch._cancelled, "NOTIFICATION_PREDELETE cancelled active SeasonBatch")
	assert_true(batch._thread == null, "NOTIFICATION_PREDELETE joined and cleared SeasonBatch._thread")
	if batch._cancel_token != null:
		assert_true(bool(batch._cancel_token.call(&"is_cancelled")), "NativeBatchCancel token flagged cancelled")


func test_drop_mid_season_after_start_ratings_without_shutdown() -> void:
	var s: GameSession = _fresh_session(_rated_native_gd(), 8102, true)
	# Advance one season so rule-13 one-season-late has both _rating_prev and _rating_batch active.
	s.pending_event = {}
	var res: Dictionary = s.cultivate(1)
	assert_true(bool(res.get("ok", false)), "cultivate(1) succeeded")
	# Explicitly re-trigger _start_ratings() mid-season after cancelling/finishing current batch to test
	# dropping directly after a mid-season _start_ratings() call with two pending batches on the session.
	if s._rating_batch != null:
		s._rating_batch.cancel()
		s._rating_batch.finish()
		s._rating_batch = null
	s._start_ratings()

	var prev_batch: SeasonBatch = s._rating_prev
	var curr_batch: SeasonBatch = s._rating_batch
	assert_true(prev_batch != null, "mid-season session holds _rating_prev")
	assert_true(curr_batch != null, "mid-season _start_ratings() started _rating_batch")
	var session_ref: WeakRef = weakref(s)

	# Drop GameSession mid-season without calling shutdown().
	s = null

	assert_true(session_ref.get_ref() == null, "mid-season GameSession freed on drop")
	assert_true(prev_batch._cancelled, "NOTIFICATION_PREDELETE cancelled _rating_prev")
	assert_true(prev_batch._thread == null, "NOTIFICATION_PREDELETE joined _rating_prev._thread")
	assert_true(curr_batch._cancelled, "NOTIFICATION_PREDELETE cancelled _rating_batch")
	assert_true(curr_batch._thread == null, "NOTIFICATION_PREDELETE joined _rating_batch._thread")


func test_explicit_shutdown_followed_by_drop_is_idempotent() -> void:
	var s: GameSession = _fresh_session(_rated_native_gd(), 8103, true)
	var batch: SeasonBatch = s._rating_batch
	assert_true(batch != null, "SeasonBatch active after new_game")
	var session_ref: WeakRef = weakref(s)

	s.shutdown()
	assert_true(s._rating_batch == null, "shutdown() cleared _rating_batch")
	assert_true(s._rating_prev == null, "shutdown() cleared _rating_prev")
	assert_true(batch._cancelled, "shutdown() cancelled SeasonBatch")
	assert_true(batch._thread == null, "shutdown() joined SeasonBatch._thread")

	# Second explicit shutdown() must be a safe no-op.
	s.shutdown()
	assert_true(s._rating_batch == null and s._rating_prev == null, "second shutdown() is idempotent")

	# Dropping triggers NOTIFICATION_PREDELETE after shutdown(); must be a clean no-op with zero double-free.
	s = null
	assert_true(session_ref.get_ref() == null, "GameSession freed cleanly after explicit shutdown()")


func test_drop_with_active_rating_worker_pool_without_shutdown() -> void:
	if not RatingWorkerPool.supported():
		return
	var s: GameSession = _fresh_session(_rated_workers_gd(), 8104, true)
	var batch: SeasonBatch = s._rating_batch
	assert_true(batch != null, "SeasonBatch started with rating_workers > 0")
	var pool: RatingWorkerPool = batch.pool
	assert_true(pool != null, "SeasonBatch attached a RatingWorkerPool")
	# Give the background thread a brief moment to enter RatingWorkerPool.begin() / run().
	OS.delay_msec(25)
	var session_ref: WeakRef = weakref(s)

	# Drop GameSession without calling shutdown() while worker pool is active.
	s = null

	assert_true(session_ref.get_ref() == null, "GameSession with RatingWorkerPool freed on drop")
	assert_true(batch._cancelled, "NOTIFICATION_PREDELETE cancelled worker-pool SeasonBatch")
	assert_true(batch._thread == null, "NOTIFICATION_PREDELETE joined worker-pool SeasonBatch._thread")
	assert_true(pool._pids.is_empty(), "RatingWorkerPool stopped and cleared all worker PIDs")
	assert_eq(pool._batch_dir, "", "RatingWorkerPool cleaned up its batch directory")
	assert_false(pool._holds_gate, "RatingWorkerPool released its global _gate mutex")

	# Verify _gate mutex is not deadlocked by acquiring/releasing via a fresh pool with 0 workers.
	var probe_pool := RatingWorkerPool.new(_rated_workers_gd(), 0, 5.0)
	assert_false(probe_pool.begin({}), "probe pool with 0 workers acquires and releases _gate cleanly")
	assert_false(probe_pool._holds_gate, "probe pool released _gate")


func test_repeated_immediate_and_delayed_session_drops_without_shutdown() -> void:
	# Stress both timing windows: dropping at 0ms (racing thread startup) and after 15ms (mid-native-batch).
	for i in 2:
		var s: GameSession = _fresh_session(_rated_native_gd(), 8105 + i, true)
		var batch: SeasonBatch = s._rating_batch
		assert_true(batch != null, "iteration %d started background SeasonBatch" % i)
		if i == 1:
			OS.delay_msec(15)
		var session_ref: WeakRef = weakref(s)
		s = null
		assert_true(session_ref.get_ref() == null, "iteration %d GameSession freed cleanly" % i)
		assert_true(batch._cancelled, "iteration %d SeasonBatch cancelled" % i)
		assert_true(batch._thread == null, "iteration %d SeasonBatch thread joined" % i)
