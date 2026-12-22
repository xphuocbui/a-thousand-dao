extends SceneTree
## Thin CLI entrypoint for the repeatable 5,000+ cultivator seasonal WorldTicker profiler
## (ADR-0014 Milestone 0 Track 2). Delegates 100% of logic to `res://tools/perf/world_ticker_profiler.gd`
## so editor/debug `-s` runs and release-export `-- --world-ticker-profile` runs share identical code.
##
## Usage (editor/debug console):
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- \
##       --seed 101 --seasons 24 --world 5000 [--ratings off|on] [--warmup 0] [--determinism] [--json]
##
## Usage (release export):
##   build/windows/TenThousandDaos.console.exe --headless -- --world-ticker-profile \
##       --seed 101 --seasons 24 --world 5000 [--ratings off|on] [--warmup 0] [--determinism] [--json]
##
## Great Projects E2E Perf & SAVE_VERSION = 3 Benchmark Mode (`--gp-bench`):
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . -s res://tools/perf/world_ticker_profile.gd -- \
##       --gp-bench --seed 101 --seasons 24 --warmup 4 --gp-warmup 200 --save-seasons 200 --save-trials 5 --world 5000 [--json]

const _Profiler := preload("res://tools/perf/world_ticker_profiler.gd")


func _init() -> void:
	quit(run_from_args(OS.get_cmdline_user_args()))


## Headless CLI entrypoint used by both `-s` execution and `AppBootstrap`'s `headless_qa` dispatcher.
static func run_from_args(args: PackedStringArray) -> int:
	if args.has("--gp-bench"):
		return _run_gp_bench(args)
	return _Profiler.run_from_args(args)


static func _run_gp_bench(args: PackedStringArray) -> int:
	var cfg: Dictionary = _Profiler.parse_args(args)
	var gp_warmup: int = maxi(0, int(_Profiler._arg(args, "--gp-warmup", "200")))
	var save_seasons: int = maxi(0, int(_Profiler._arg(args, "--save-seasons", "200")))
	var save_trials: int = maxi(1, int(_Profiler._arg(args, "--save-trials", "5")))
	var section_breakdown: bool = args.has("--section-breakdown")

	var gd: GameData = GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.ratings_on)
	var world_size: int = maxi(1, int(cfg.world))
	gd.world_gen().people.world_cultivators = world_size
	gd.world_gen().people.world_cultivators_min = world_size
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)

	# 1) Full unmodified WorldTicker profile at cfg.warmup (default 4) on 5,000-cultivator world.
	var base_profile: Dictionary = _Profiler.run_profile(gd, tree, cfg)

	# 2) Sparse S6_gp sub-step timing breakdown on a gp_warmup-season evolved 5,000-cultivator world.
	var s6_gp_res: Dictionary = _profile_s6_gp(gd, tree, int(cfg.seed), gp_warmup, int(cfg.seasons), bool(cfg.ratings_on))

	# 3) SAVE_VERSION = 3 populated save/load benchmark at save_seasons.
	var save_res: Dictionary = _benchmark_save_load(gd, tree, int(cfg.seed), save_seasons, save_trials, section_breakdown)

	var out := {
		"base_profile": base_profile,
		"s6_gp_profile": s6_gp_res,
		"save_benchmark": save_res,
	}
	if bool(cfg.json):
		print(JSON.stringify(out))
	else:
		_Profiler.print_report(base_profile)
		print("")
		print("=== Great Projects Sparse S6_gp Sub-Step Profile (warmup=%d, seasons=%d) ===" % [gp_warmup, int(cfg.seasons)])
		print("Active Great Projects: start=%d -> end=%d (completed=%d, refined=%d)" % [
			int(s6_gp_res.gp_count_start), int(s6_gp_res.gp_count_end),
			int(s6_gp_res.gp_completed_end), int(s6_gp_res.gp_refined_end),
		])
		print("%-20s %9s %9s %9s %9s %9s %9s" % ["Sub-Step", "Mean(ms)", "p50(ms)", "p95(ms)", "p99(ms)", "Min(ms)", "Max(ms)"])
		print("-".repeat(80))
		for k in ["S6_gp", "S6_gp_step", "S6_gp_flows", "S7_gp_upkeep", "S6_provinces_evolved", "TOTAL_evolved"]:
			var st: Dictionary = s6_gp_res.stats.get(k, {})
			print("%-20s %9.3f %9.3f %9.3f %9.3f %9.3f %9.3f" % [
				str(k),
				float(st.get("mean", 0.0)), float(st.get("p50", 0.0)),
				float(st.get("p95", 0.0)), float(st.get("p99", 0.0)),
				float(st.get("min", 0.0)), float(st.get("max", 0.0)),
			])
		print("S6_gp <= 2.0 ms mean: %s | S6_provinces_evolved <= 5.0 ms mean: %s | TOTAL_evolved <= 150 ms mean: %s (p99 <= 250 ms: %s)" % [
			"PASS" if bool(s6_gp_res.pass_s6_gp) else "FAIL",
			"PASS" if bool(s6_gp_res.pass_s6_provinces) else "FAIL",
			"PASS" if bool(s6_gp_res.pass_total_mean) else "FAIL",
			"PASS" if bool(s6_gp_res.pass_total_p99) else "FAIL",
		])
		print("")
		print("=== SAVE_VERSION = %d Populated Snapshot Benchmark (%d seasons, %d trials) ===" % [
			int(save_res.save_version), int(save_res.seasons_simulated), int(save_res.trials),
		])
		print("World scale: living_cultivators=%d | people=%d | items=%d | ties=%d | events=%d | great_projects=%d" % [
			int(save_res.living_cultivators), int(save_res.people_total), int(save_res.items),
			int(save_res.ties), int(save_res.events), int(save_res.gp_count),
		])
		print("Snapshot size: %d bytes (%.3f MiB) | great_projects table: %d bytes (%.3f KiB, %.4f%% of snapshot) | <= 25.0 MiB: %s" % [
			int(save_res.bytes), float(save_res.mib),
			int(save_res.gp_bytes), float(save_res.gp_bytes) / 1024.0,
			100.0 * float(save_res.gp_bytes) / maxf(1.0, float(save_res.bytes)),
			"PASS" if bool(save_res.pass_size) else "FAIL",
		])
		print("Top save tables (MiB): %s" % str(save_res.top_tables_mib))
		print("Save time (s): mean=%.3f | p50=%.3f | p95=%.3f | max=%.3f | <= 2.0 s p95: %s" % [
			float(save_res.save_s.mean), float(save_res.save_s.p50),
			float(save_res.save_s.p95), float(save_res.save_s.max),
			"PASS" if bool(save_res.pass_save_p95) else "FAIL",
		])
		print("Load time (s): mean=%.3f | p50=%.3f | p95=%.3f | max=%.3f | <= 2.0 s p95: %s | roundtrip_ok=%s" % [
			float(save_res.load_s.mean), float(save_res.load_s.p50),
			float(save_res.load_s.p95), float(save_res.load_s.max),
			"PASS" if bool(save_res.pass_load_p95) else "FAIL",
			str(save_res.roundtrip_ok),
		])
	return 0


static func _profile_s6_gp(
	gd: GameData,
	tree: DaoDoTree,
	seed_v: int,
	warmup: int,
	seasons: int,
	ratings_on: bool
) -> Dictionary:
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_v))
	var year: int = builder.current_year
	var season: int = 0
	var ticker: WorldTicker = _Profiler._wire_ticker(gd, db, tree, ratings_on)

	for _w in warmup:
		ticker.tick(rng, year, season)
		season += 1
		if season >= spy:
			season = 0
			year += 1

	var gp_start: int = db.count(GreatProjects.TABLE)
	var s_step: Array = []
	var s_flows: Array = []
	var s_gp: Array = []
	var s_upkeep: Array = []
	var s_prov: Array = []
	var s_tot: Array = []

	for _i in seasons:
		# Snapshot the small great_projects table + current event ids so the sub-step timing probe
		# measures real pending_upkeep/pending_npc_alloc work without double-stepping seasons_left.
		var gp_snap: Array = []
		for r_v in db.all(GreatProjects.TABLE):
			if r_v is Dictionary:
				gp_snap.append((r_v as Dictionary).duplicate(true))
		var ev_ids_before: Dictionary = {}
		for e_v in db.all("events"):
			if e_v is Dictionary:
				ev_ids_before[str((e_v as Dictionary).get("id", ""))] = true

		var t_step0: int = Time.get_ticks_usec()
		GreatProjects.season_step(gd, db, year, season)
		var step_us: int = Time.get_ticks_usec() - t_step0

		var t_flow0: int = Time.get_ticks_usec()
		var _sig: int = GreatProjects.state_signature(db)
		var _flows: Dictionary = GreatProjects.province_flow_maps(gd, db)
		var flow_us: int = Time.get_ticks_usec() - t_flow0

		var t_up0: int = Time.get_ticks_usec()
		var _bills: Dictionary = GreatProjects.upkeep_bills_by_sect(gd, db)
		var up_us: int = Time.get_ticks_usec() - t_up0

		# Restore exact pre-probe GP records and remove probe-emitted events before running the real tick.
		for cur_v in db.all(GreatProjects.TABLE).duplicate():
			if cur_v is Dictionary:
				db.remove(GreatProjects.TABLE, str((cur_v as Dictionary).get("id", "")))
		for orig_v in gp_snap:
			db.put(GreatProjects.TABLE, (orig_v as Dictionary).duplicate(true))
		for e_v in db.all("events").duplicate():
			if e_v is Dictionary:
				var eid: String = str((e_v as Dictionary).get("id", ""))
				if eid != "" and not ev_ids_before.has(eid):
					db.remove("events", eid)

		var prof: Dictionary = {}
		ticker.profile_us = prof
		var t_tick0: int = Time.get_ticks_usec()
		ticker.tick(rng, year, season)
		var tick_us: int = Time.get_ticks_usec() - t_tick0
		ticker.profile_us = null

		s_step.append(float(step_us) / 1000.0)
		s_flows.append(float(flow_us) / 1000.0)
		s_gp.append(float(step_us + flow_us) / 1000.0)
		s_upkeep.append(float(up_us) / 1000.0)
		s_prov.append(float(int(prof.get("S6_provinces", 0))) / 1000.0)
		s_tot.append(float(int(prof.get("TOTAL", tick_us))) / 1000.0)

		season += 1
		if season >= spy:
			season = 0
			year += 1

	var completed: int = 0
	var refined: int = 0
	for r_v in db.all(GreatProjects.TABLE):
		if r_v is Dictionary:
			var r: Dictionary = r_v as Dictionary
			var n_k: int = GreatProjects.stage_count(gd, str(r.get("kind", "")))
			if int(r.get("stage", 0)) >= n_k and n_k > 0:
				completed += 1
			if int(r.get("refinement", 0)) >= 1:
				refined += 1

	var stats := {
		"S6_gp": _Profiler._compute_stats(s_gp),
		"S6_gp_step": _Profiler._compute_stats(s_step),
		"S6_gp_flows": _Profiler._compute_stats(s_flows),
		"S7_gp_upkeep": _Profiler._compute_stats(s_upkeep),
		"S6_provinces_evolved": _Profiler._compute_stats(s_prov),
		"TOTAL_evolved": _Profiler._compute_stats(s_tot),
	}
	return {
		"warmup": warmup,
		"seasons": seasons,
		"gp_count_start": gp_start,
		"gp_count_end": db.count(GreatProjects.TABLE),
		"gp_completed_end": completed,
		"gp_refined_end": refined,
		"stats": stats,
		"pass_s6_gp": float(stats.S6_gp.mean) <= 2.0,
		"pass_s6_provinces": float(stats.S6_provinces_evolved.mean) <= 5.0,
		"pass_total_mean": float(stats.TOTAL_evolved.mean) <= 150.0,
		"pass_total_p99": float(stats.TOTAL_evolved.p99) <= 250.0,
	}


static func _benchmark_save_load(
	gd: GameData,
	tree: DaoDoTree,
	seed_v: int,
	seasons: int,
	trials: int,
	include_table_breakdown: bool = false
) -> Dictionary:
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var session := GameSession.new(gd, null, tree)
	session.new_game(seed_v, {"name": "PerfBench", "gender": "male", "origin": "tan_tu"})
	for _i in seasons:
		session.ticker.tick(session.rng, session.year, session.season)
		session.season += 1
		if session.season >= spy:
			session.season = 0
			session.year += 1

	var store := SaveStore.new("user://gp_bench_tmp")
	var slot: String = "gp_bench_200s"
	var save_times_s: Array = []
	var load_times_s: Array = []
	var bytes_n: int = 0
	var uncompressed_bytes_n: int = 0
	var all_ok: bool = true
	var gp_count: int = session.db.count(GreatProjects.TABLE)

	for _t in trials:
		var ts0: int = Time.get_ticks_usec()
		var w_err: int = session.save_to_store(store, slot)
		var save_s: float = float(Time.get_ticks_usec() - ts0) / 1000000.0
		save_times_s.append(save_s)
		if w_err != OK:
			all_ok = false
		if bytes_n == 0:
			uncompressed_bytes_n = store.last_write_uncompressed_bytes
			bytes_n = store.last_write_stored_bytes
			if bytes_n <= 0:
				var abs_p: String = store.describe_path(slot)
				bytes_n = FileAccess.get_file_as_bytes(abs_p).size()

		var loader := GameSession.new(gd, null, tree)
		var tl0: int = Time.get_ticks_usec()
		var l_res: Dictionary = loader.load_from_store(store, slot)
		var load_s: float = float(Time.get_ticks_usec() - tl0) / 1000000.0
		load_times_s.append(load_s)
		if not bool(l_res.get("ok", false)) or loader.db == null or loader.db.count(GreatProjects.TABLE) != gp_count:
			all_ok = false

	# Avoid redundant full-world to_dict() + JSON.stringify() unless --section-breakdown is explicitly requested.
	var gp_bytes: int = JSON.stringify(session.db.table_view(GreatProjects.TABLE), "", false, true).to_utf8_buffer().size()
	var top_tables_mib: Dictionary = {}
	if include_table_breakdown:
		var doc_probe: Dictionary = session.to_dict(false)
		var db_tables: Dictionary = doc_probe.get("db", {}).get("tables", {}) if doc_probe.get("db", null) is Dictionary else {}
		var table_sizes: Array = []
		for tname in db_tables:
			var t_bytes: int = (
				gp_bytes
				if str(tname) == GreatProjects.TABLE
				else JSON.stringify(db_tables[tname], "", false, true).to_utf8_buffer().size()
			)
			table_sizes.append([str(tname), t_bytes])
		table_sizes.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
		for idx in mini(6, table_sizes.size()):
			var row: Array = table_sizes[idx]
			top_tables_mib[str(row[0])] = snappedf(float(int(row[1])) / (1024.0 * 1024.0), 0.001)

	store.delete(slot)
	var mib: float = float(bytes_n) / (1024.0 * 1024.0)
	var save_st: Dictionary = _Profiler._compute_stats(save_times_s)
	var load_st: Dictionary = _Profiler._compute_stats(load_times_s)
	var sc: Dictionary = _Profiler._scale_snapshot(session.db)
	return {
		"save_version": GameSession.SAVE_VERSION,
		"seasons_simulated": seasons,
		"trials": trials,
		"living_cultivators": int(sc.living_cultivators),
		"people_total": int(sc.people_total),
		"items": int(sc.items),
		"ties": int(sc.ties),
		"events": int(sc.events),
		"gp_count": gp_count,
		"bytes": bytes_n,
		"mib": snappedf(mib, 0.001),
		"uncompressed_bytes": uncompressed_bytes_n,
		"uncompressed_mib": snappedf(float(uncompressed_bytes_n) / (1024.0 * 1024.0), 0.001),
		"gp_bytes": gp_bytes,
		"breakdown_computed": include_table_breakdown,
		"top_tables_mib": top_tables_mib,
		"save_s": save_st,
		"load_s": load_st,
		"roundtrip_ok": all_ok,
		"pass_size": mib <= 25.0,
		"pass_save_p95": float(save_st.p95) <= 2.0,
		"pass_load_p95": float(load_st.p95) <= 2.0,
	}
