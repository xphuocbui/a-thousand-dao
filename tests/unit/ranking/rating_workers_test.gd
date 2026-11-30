extends DaoTestSuite
## ADR-0003 decisions 13 & 13a (worker processes, bootstrap `--rating-worker` user-arg dispatch, and
## `TTD_RATING_WORKER=1` recursion guard): a season batch run in worker processes gives exactly the results of the same
## batch run on threads, a worker failure or recursion guard falls back to threads with the same results, and worker CLI
## args never emit `-s` / `--script` and omit `--path` in exported template builds.

const BUDGET := 240
const _Bootstrap := preload("res://src/app/bootstrap.gd")
const _RatingWorker := preload("res://src/gameplay/combat/ranking/rating_worker.gd")


static var _on: GameData


static func _gd_on() -> GameData:
	if _on == null:
		_on = GameData.load_from("res://assets/data")
		var cast: int = 0
		for n in Dictionary(_on.file("world_history").get("living_cast_by_realm", {})).values():
			cast += int(n)
		_on.world_gen().people.world_cultivators = cast + 80
		_on.world_gen().people.world_cultivators_min = 0
		var k: Dictionary = _on.file("combat_rankings")
		k["enabled"] = true
		k["season_fight_budget"] = BUDGET
		k["worldgen_fight_budget"] = 120
		_on.file(RatingService.WORKERS_FILE)["rating_workers"] = 0   # the session itself on threads; the test adds a pool
	return _on


func _session(seed: int) -> GameSession:
	var llm := LlmService.new(_gd_on())
	llm.enabled = false
	var s := GameSession.new(_gd_on(), llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(seed, {"mode": "roll", "name": "Thí Sinh", "gender": "male", "origin": "tan_tu"})
	return s


## Two identical plans of the season's batch (planning reads the same state twice), with the build files the workers
## need.
func _two_plans(s: GameSession) -> Array:
	var out: Array = []
	for i in 2:
		var b: SeasonBatch = s.ratings.plan_season(s.seed_value, s.season_index(), s.year, s.season, s.player, s.sheet())
		for p in b.panels:
			if s.ratings._compiled.has(p.id):
				b.builds[p.id] = s.ratings._compiled[p.id].build
		for f in b.pairs:
			b.builds[f.a] = s.ratings._compiled[f.a].build
			b.builds[f.b] = s.ratings._compiled[f.b].build
		out.append(b)
	return out


static func _results(b: SeasonBatch) -> Array:
	return [b.panels.map(func(p): return [p.id, p.result, p.counts]), b.pairs.map(func(f): return [f.a, f.b, f.index, f.score]),
		b.panel_fights, b.pair_fights]


func test_a_batch_in_worker_processes_matches_threads_exactly() -> void:
	var s := _session(41)
	var plans: Array = _two_plans(s)
	var threads: SeasonBatch = plans[0]
	var procs: SeasonBatch = plans[1]
	threads.run(true)
	procs.pool = RatingWorkerPool.new(_gd_on(), 4, 120.0)
	procs.run(true)
	assert_true(procs.worker_tasks > 0, "fights ran in worker processes (%d tasks)" % procs.worker_tasks)
	assert_eq(procs.fallback_tasks, 0, "no task fell back to threads")
	assert_false(RatingWorkerPool.is_worker_context(), "parent restores TTD_RATING_WORKER after spawning workers")
	assert_true(threads.pair_fights + threads.panel_fights > 0, "the batch had fights to run")
	assert_eq(_results(procs), _results(threads), "every panel result, rung count and pair score identical")
	s.shutdown()


func test_a_failed_worker_falls_back_to_threads_with_the_same_results() -> void:
	var s := _session(42)
	var plans: Array = _two_plans(s)
	var threads: SeasonBatch = plans[0]
	var broken: SeasonBatch = plans[1]
	threads.run(true)
	broken.pool = RatingWorkerPool.new(_gd_on(), 4, 0.0)   # no time at all: every worker is killed
	broken.run(true)
	assert_eq(broken.worker_tasks, 0, "no worker result was used")
	assert_true(broken.fallback_tasks > 0, "every task fell back to threads (%d)" % broken.fallback_tasks)
	assert_eq(_results(broken), _results(threads), "the same results, only slower")
	s.shutdown()


func test_worker_count_follows_the_knob() -> void:
	assert_eq(RatingWorkerPool.worker_count(0, 12), 0, "0 means threads only")
	var auto: int = RatingWorkerPool.worker_count(-1, 12)
	assert_eq(auto, clampi(OS.get_processor_count() - 2, 0, 12), "-1 means the core count minus 2, capped")
	assert_true(RatingWorkerPool.worker_count(9999, 12) <= OS.get_processor_count(), "never more workers than cores")


func test_worker_args_template_vs_editor_never_use_script_flag() -> void:
	var tpl_args: PackedStringArray = RatingWorkerPool.build_worker_args("/tmp/batch_1", 2, 8, true, "C:/ignored")
	assert_eq(
		tpl_args,
		PackedStringArray(["--headless", "--", "--rating-worker", "--dir=/tmp/batch_1", "--slice=2", "--of=8"]),
		"release template args omit --path and -s and dispatch via -- --rating-worker"
	)
	assert_false(tpl_args.has("-s"), "template args never pass -s")
	assert_false(tpl_args.has("--script"), "template args never pass --script")
	assert_false(tpl_args.has("--path"), "template args never pass --path")

	var ed_args: PackedStringArray = RatingWorkerPool.build_worker_args("/tmp/batch_2", 0, 4, false, "C:/game_root")
	assert_eq(
		ed_args,
		PackedStringArray(["--headless", "--path", "C:/game_root", "--", "--rating-worker", "--dir=/tmp/batch_2", "--slice=0", "--of=4"]),
		"editor args pass --path before -- and dispatch via -- --rating-worker"
	)
	assert_false(ed_args.has("-s"), "editor args never pass -s")
	assert_false(ed_args.has("--script"), "editor args never pass --script")


func test_rating_worker_parse_args_and_bootstrap_dispatch() -> void:
	var parsed: Dictionary = _RatingWorker.parse_args(
		PackedStringArray(["--rating-worker", "--dir=C:/work/b1", "--slice=3", "--of=12"])
	)
	assert_true(bool(parsed.is_worker), "recognizes --rating-worker flag")
	assert_eq(str(parsed.dir), "C:/work/b1", "parses --dir=")
	assert_eq(int(parsed.slice), 3, "parses --slice=")
	assert_eq(int(parsed.of), 12, "parses --of=")

	var non_worker: Dictionary = _RatingWorker.parse_args(PackedStringArray(["--demo", "--of=0"]))
	assert_false(bool(non_worker.is_worker), "non-worker args do not match --rating-worker")
	assert_eq(str(non_worker.dir), "", "missing --dir defaults to empty")
	assert_eq(int(non_worker.slice), 0, "missing --slice defaults to 0")
	assert_eq(int(non_worker.of), 1, "--of clamps to at least 1")

	assert_eq(
		_RatingWorker.run_from_args(PackedStringArray(["--rating-worker"])),
		3,
		"missing --dir returns exit code 3 immediately"
	)

	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--rating-worker", "--dir=x"]), ""),
		_Bootstrap.ACTION_WORKER,
		"--rating-worker dispatches to worker even without env sentinel"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--rating-worker", "--dir=x"]), "1"),
		_Bootstrap.ACTION_WORKER,
		"--rating-worker with TTD_RATING_WORKER=1 dispatches to worker"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--demo"]), ""),
		_Bootstrap.ACTION_GAME,
		"normal user args boot the main game scene"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray([]), "1"),
		_Bootstrap.ACTION_ABORT_NESTED,
		"TTD_RATING_WORKER=1 without --rating-worker aborts instead of booting map_screen"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--demo"]), "1"),
		_Bootstrap.ACTION_ABORT_NESTED,
		"TTD_RATING_WORKER=1 blocks game boot even with other user args"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--world-ticker-profile", "--seed", "101"]), ""),
		_Bootstrap.ACTION_WORLD_PROFILE,
		"--world-ticker-profile dispatches to release-export WorldTicker profiler"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--world-ticker-profile"]), "1"),
		_Bootstrap.ACTION_ABORT_NESTED,
		"TTD_RATING_WORKER=1 recursion guard takes precedence over --world-ticker-profile"
	)
	assert_eq(
		_Bootstrap.resolve_action(PackedStringArray(["--rating-worker", "--world-ticker-profile"]), ""),
		_Bootstrap.ACTION_WORKER,
		"--rating-worker takes precedence over --world-ticker-profile"
	)
	var bootstrap_src: String = FileAccess.get_file_as_string("res://src/app/bootstrap.gd")
	assert_false(
		bootstrap_src.contains("preload(\"res://src/core/perf/"),
		"AppBootstrap must load WorldTickerProfiler dynamically (never preload)"
	)
	assert_eq(
		str(ProjectSettings.get_setting("application/run/main_scene", "")),
		"res://src/app/bootstrap.tscn",
		"project.godot main_scene points to minimal bootstrap scene"
	)


func test_recursion_guard_falls_back_to_worker_thread_pool_with_identical_results() -> void:
	var s := _session(43)
	var plans: Array = _two_plans(s)
	var threads: SeasonBatch = plans[0]
	var guarded: SeasonBatch = plans[1]
	threads.run(true)

	var had_env: bool = OS.has_environment(RatingWorkerPool.WORKER_ENV_VAR)
	var prev_env: String = OS.get_environment(RatingWorkerPool.WORKER_ENV_VAR) if had_env else ""
	OS.set_environment(RatingWorkerPool.WORKER_ENV_VAR, "1")
	var inside_ctx: bool = RatingWorkerPool.is_worker_context()
	var sup_inside: bool = RatingWorkerPool.supported()
	guarded.pool = RatingWorkerPool.new(_gd_on(), 4, 120.0)
	var begin_ok: bool = guarded.pool.begin(guarded.builds)
	guarded.run(true)
	if had_env:
		OS.set_environment(RatingWorkerPool.WORKER_ENV_VAR, prev_env)
	else:
		OS.unset_environment(RatingWorkerPool.WORKER_ENV_VAR)

	assert_true(inside_ctx, "TTD_RATING_WORKER=1 activates worker context guard")
	assert_false(sup_inside, "supported() is false inside TTD_RATING_WORKER=1 context")
	assert_false(begin_ok, "pool.begin() refuses nested process spawning under TTD_RATING_WORKER=1")
	assert_true(guarded.ran, "batch completed on WorkerThreadPool fallback")
	assert_eq(guarded.worker_tasks, 0, "zero tasks ran in nested worker processes")
	assert_eq(guarded.pool.wave_stats.size(), 0, "no worker wave was dispatched under recursion guard")
	assert_true(guarded.panel_fights + guarded.pair_fights > 0, "all fights executed on WorkerThreadPool fallback")
	assert_eq(_results(guarded), _results(threads), "fallback results are bit-identical to threads")
	s.shutdown()
