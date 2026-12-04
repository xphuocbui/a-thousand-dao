extends DaoTestSuite
## Regression tests for multi-life autoplay memory teardown, SessionTeardown
## cache eviction (including NativePack dead-weakref pruning), GameSession.shutdown()
## transient cleanup, and bounded free-action execution in tools/balance/autoplay.gd.

const Autoplay := preload("res://tools/balance/autoplay.gd")
const _NativePack := preload("res://src/gameplay/combat/fight/native/native_pack.gd")
const _SessionTeardown := preload("res://src/gameplay/session/session_teardown.gd")

static var _small_frozen_gd: GameData = null
static var _shared_tree: DaoDoTree = null


func _small_gd() -> GameData:
	if _small_frozen_gd == null:
		var gd := GameData.load_from(GameData.DEFAULT_DIR)
		assert_eq(gd.registry.errors.size(), 0, "GameData loads cleanly")
		gd.file("combat_rankings")["enabled"] = false
		gd.world_gen().people.world_cultivators = 20
		gd.world_gen().people.world_cultivators_min = 20
		if gd.registry.has_file(WorldBuilder.HISTORY_FILE):
			var hist: Dictionary = gd.file(WorldBuilder.HISTORY_FILE)
			hist["people"] = []
			hist["beasts"] = []
			hist["ties"] = []
			hist["cast_builds"] = {}
		gd.freeze()
		_small_frozen_gd = gd
	return _small_frozen_gd


func _tree_for(gd: GameData) -> DaoDoTree:
	if _shared_tree == null:
		_shared_tree = TestFixtures._tree if TestFixtures._tree != null else DaoDoTree.load_map(gd)
	return _shared_tree


func _run_short_session_life(gd: GameData, tree: DaoDoTree, seed_v: int, seasons: int) -> Dictionary:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, tree)
	s.ratings_background = false
	var init_res: Dictionary = s.new_game(seed_v, {
		"mode": "roll", "name": "TeardownTest", "gender": "male",
		"origin": "gia_toc", "edge": true, "tribulation_enabled": false,
	})
	var db_id: int = s.db.get_instance_id()
	var db_wr: WeakRef = weakref(s.db)
	var sess_wr: WeakRef = weakref(s)

	# Populate transient caches and a compiled FighterProfile to verify NativePack pruning on shutdown.
	s.cache_put("probe_key", {"seed": seed_v})
	var k := CombatConstants.from_game_data(gd)
	var prof: FighterProfile = FighterCompiler.compile(s.player, gd, s.db, s.sheet())
	if prof != null and FightBackend.is_native_available():
		var core: Object = FightBackend.get_core()
		if core != null:
			var nk: RefCounted = _NativePack.pack_constants_cached(core, k)
			if nk != null:
				_NativePack.pack_profile_cached(core, nk, k, prof)
	prof = null
	k = null

	for _i in seasons:
		if s.life_over:
			break
		if not s.pending_perk_offer.is_empty():
			s.commit_perk(str(s.pending_perk_offer[0]))
		elif s.has_pending_way_glimpse():
			s.way_pick_glimpse("")
		elif s.has_pending_mercy():
			s.choose_mercy(false)
		elif s.has_pending_event():
			s.choose(0)
		else:
			s.cultivate(1)

	s.shutdown()
	return {
		"ok": bool(init_res.get("ok", false)),
		"db_id": db_id,
		"db_wr": db_wr,
		"sess_wr": sess_wr,
	}


func test_sequential_sessions_evict_caches_release_world_db_and_bound_memory() -> void:
	var gd: GameData = _small_gd()
	var tree: DaoDoTree = _tree_for(gd)
	_SessionTeardown.ensure_registered()
	_NativePack.prune_caches()

	var orphans_start: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var mem_after_first_mb: float = 0.0
	var obj_after_first: int = 0
	var mem_after_last_mb: float = 0.0
	var obj_after_last: int = 0
	var np_prof_after_last: int = -1
	var failures: Array[String] = []

	# Collect checks inside the loop without invoking GdUnit4 asserts (each assert allocates
	# report objects that would skew OBJECT_COUNT delta).
	var seeds: Array[int] = [501, 502, 503, 504]
	for idx in seeds.size():
		var info: Dictionary = _run_short_session_life(gd, tree, seeds[idx], 16)
		var db_id: int = int(info.db_id)
		var db_wr: WeakRef = info.db_wr as WeakRef
		var sess_wr: WeakRef = info.sess_wr as WeakRef
		if not bool(info.ok):
			failures.append("seed %d new_game failed" % seeds[idx])
		if sess_wr.get_ref() != null:
			failures.append("seed %d GameSession survived return" % seeds[idx])
		if db_wr.get_ref() != null:
			failures.append("seed %d WorldDB survived return" % seeds[idx])
		if WorldSimBackend._geo_cache.has(db_id):
			failures.append("seed %d WorldSimBackend._geo_cache not evicted" % seeds[idx])
		if BuildGenerator._power_cache_by_db.has(db_id):
			failures.append("seed %d BuildGenerator._power_cache_by_db not evicted" % seeds[idx])
		if Provinces._order.has(db_id):
			failures.append("seed %d Provinces._order not evicted" % seeds[idx])
		if WorldEconomy._markets_cache.has(db_id):
			failures.append("seed %d WorldEconomy._markets_cache not evicted" % seeds[idx])
		if WorldMoney._mine_places_cache.has(db_id):
			failures.append("seed %d WorldMoney._mine_places_cache not evicted" % seeds[idx])
		if InteractionService._open_loans_cache.has(db_id):
			failures.append("seed %d InteractionService._open_loans_cache not evicted" % seeds[idx])
		if GreatProjects._pending_shocks.has(db_id):
			failures.append("seed %d GreatProjects._pending_shocks not evicted" % seeds[idx])
		if MarketEval._npc_tags_by_db.has(db_id):
			failures.append("seed %d MarketEval._npc_tags_by_db not evicted" % seeds[idx])
		if MarketPavilion._cached_mkt != null:
			failures.append("seed %d MarketPavilion._cached_mkt not evicted" % seeds[idx])
		if SectPolitics._for_db == db_id:
			failures.append("seed %d SectPolitics._for_db not evicted" % seeds[idx])
		if EventConditions._db_cast_cache_id == db_id:
			failures.append("seed %d EventConditions._db_cast_cache_id not evicted" % seeds[idx])
		if MapChange._cycle_db_id == db_id:
			failures.append("seed %d MapChange._cycle_db_id not evicted" % seeds[idx])

		var cur_mem_mb: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
		var cur_objs: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		if idx == 0:
			mem_after_first_mb = cur_mem_mb
			obj_after_first = cur_objs
		elif idx == seeds.size() - 1:
			mem_after_last_mb = cur_mem_mb
			obj_after_last = cur_objs
			np_prof_after_last = _NativePack._profile_cache.size()

	var orphans_end: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_true(failures.is_empty(), "teardown/cache eviction failures:\n" + "\n".join(failures))
	assert_eq(orphans_end - orphans_start, 0, "0 orphan nodes across 4 sequential sessions")
	assert_eq(np_prof_after_last, 0, "NativePack._profile_cache dead entries pruned on shutdown")
	assert_true(
		mem_after_last_mb - mem_after_first_mb < 8.0,
		"static memory plateaus across sequential lives (delta=%.2f MB)" % (mem_after_last_mb - mem_after_first_mb)
	)
	assert_true(
		obj_after_last - obj_after_first <= 12,
		"OBJECT_COUNT stays bounded after NativePack dead-weakref pruning (delta=%d)" % (obj_after_last - obj_after_first)
	)


func test_shutdown_clears_transient_caches_and_preserves_read_handles() -> void:
	var gd: GameData = _small_gd()
	var tree: DaoDoTree = _tree_for(gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, tree)
	s.ratings_background = false
	s.new_game(601, {"mode": "roll", "name": "ShutdownClean", "gender": "male", "origin": "gia_toc", "edge": true})
	s.cache_put("k1", 123)
	s.last_rating_batch = {"season": 1}
	s.last_tribulation = {"step_id": "probe"}
	s.ratings._compiled["p_fake"] = {"sig": "x"}
	assert_true(s.resolver.rating_clock.is_valid(), "rating_clock wired before shutdown")
	assert_true(s.resolver.kill_npc_fn.is_valid(), "kill_npc_fn wired before shutdown")

	s.shutdown()

	assert_true(s._read_cache.is_empty(), "shutdown() clears _read_cache")
	assert_true(s.last_rating_batch.is_empty(), "shutdown() clears last_rating_batch")
	assert_true(s.last_tribulation.is_empty(), "shutdown() clears last_tribulation")
	assert_true(s.ratings._compiled.is_empty(), "shutdown() clears ratings._compiled")
	assert_false(s.resolver.rating_clock.is_valid(), "shutdown() disconnects resolver.rating_clock")
	assert_false(s.resolver.kill_npc_fn.is_valid(), "shutdown() disconnects resolver.kill_npc_fn")
	assert_true(s.db != null and s.builds != null, "shutdown() preserves db/builds for post-shutdown read probes")
	# Second call must remain idempotent.
	s.shutdown()


func test_autoplay_runner_multi_life_completes_without_free_action_spin() -> void:
	var gd: GameData = _small_gd()
	var tree: DaoDoTree = _tree_for(gd)
	var cfg: Dictionary = Autoplay.parse_args(PackedStringArray([
		"--seeds", "701,702,703",
		"--origins", "gia_toc",
		"--world", "20",
		"--max-turns", "60",
		"--ratings", "off",
		"--tribulation", "off",
	]))
	var runner := Autoplay.Runner.new(gd, tree, cfg)

	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var rows: Array = []
	var mem_after_first: float = 0.0
	for i in cfg.seeds.size():
		var row: Dictionary = runner.run_life(int(cfg.seeds[i]), "gia_toc", 0)
		rows.append(row)
		assert_true(float(row.death_age) > 16.5, "life %d advanced time cleanly (age=%.2f)" % [int(cfg.seeds[i]), float(row.death_age)])
		assert_eq(int(row.get("spin_breaks", 0)), 0, "life %d finished without triggering free-action spin breaker" % int(cfg.seeds[i]))
		assert_true(int(row.turn) > 0, "life %d executed decision turns" % int(cfg.seeds[i]))
		if i == 0:
			mem_after_first = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)

	var mem_after_last: float = float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "autoplay Runner leaves 0 orphan nodes")
	assert_true(
		mem_after_last - mem_after_first < 8.0,
		"autoplay Runner multi-life static memory plateaus cleanly (delta=%.2f MB)" % (mem_after_last - mem_after_first)
	)

	var summary: Dictionary = runner.build_summary(rows, cfg.origins, 1.0)
	var parsed: Variant = JSON.parse_string(runner.format_json(rows, summary))
	assert_true(parsed is Dictionary, "autoplay format_json produces valid JSON object")
	var pd: Dictionary = parsed as Dictionary
	assert_eq(int(pd.summary.lives_count), 3, "merged/batch JSON summary has 3 lives")
	assert_eq(Array(pd.lives).size(), 3, "JSON lives array has 3 entries")
	for req_key in ["probe", "policy", "edge", "dao", "tribulation", "ratings", "world_size", "per_gate", "attempts_by_gate", "per_step", "by_origin", "loop_totals"]:
		assert_true((pd.summary as Dictionary).has(req_key), "summary exposes key '%s'" % req_key)
