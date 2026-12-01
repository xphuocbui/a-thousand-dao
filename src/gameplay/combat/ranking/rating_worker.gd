class_name RatingWorker
extends SceneTree
## A rating worker process (ADR-0003 decisions 13 & 13a): a headless copy of the game, started by
## [RatingWorkerPool] for one season batch, that runs its share of each of the batch's waves and writes the results.
## It reads only files in its batch folder, in Godot's binary Variant format (never JSON: JSON's float parse is not
## exact): the batch file (the coordinator's data snapshot and every fighter's build file) once, then each wave's job
## file. It rebuilds each fighter from its build file exactly as the coordinator compiled it
## ([method FighterCompiler.from_build_file]) and runs the same [RatingService] code the threads run, so its results are
## identical to a threaded run.
##
## Started via bootstrap user-arg dispatch (works in both editor and Godot 4.7.1 release exports):
##   <godot binary> --headless [--path <project>] -- --rating-worker --dir=<folder> --slice=<i> --of=<n>
## Direct `-s res://src/gameplay/combat/ranking/rating_worker.gd -- ...` remains supported for editor/dev tooling.
## Then for k = 1, 2, …: it waits for `job_<k>.bin` (or `quit`), runs tasks i, i + n, i + 2n, … of it (dealt round
## robin: a batch lists its costly top-realm fights first) and writes `out_<k>_<i>.bin`. A task is ["p", id, realm, warm,
## start_k, coarse, counts, game_seed, season] (a panel), ["f", a, b, seed] (a pair fight), or ["m", id_a, id_b, seed,
## swap_sides] (a Market Auction mirror duel); the result is {index: [result, counts]} for a panel, {index: score} for a
## pair fight, and {index: [win_code, a_hp_frac, b_hp_frac]} for a mirror duel. It quits on `quit`, or when no job comes
## for the batch file's idle_s (a coordinator that died).


## Non-zero exit code when the worker is asked to run the native fight backend without the native extension loaded
## (ADR-0015 decision 8: worker refuses its share so ADR-0003's thread fallback executes it).
const EXIT_BACKEND_UNAVAILABLE := 4


func _init() -> void:
	OS.set_environment(RatingWorkerPool.WORKER_ENV_VAR, "1")
	quit(run_from_args(OS.get_cmdline_user_args()))


static func _arg(args: PackedStringArray, key: String, dflt: String) -> String:
	for a in args:
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return dflt


## Parses worker user arguments from [method OS.get_cmdline_user_args] (ADR-0003 decision 13a; ADR-0015 decision 8).
static func parse_args(args: PackedStringArray) -> Dictionary:
	return {
		"is_worker": args.has(RatingWorkerPool.WORKER_FLAG),
		"dir": _arg(args, "--dir", ""),
		"slice": int(_arg(args, "--slice", "0")),
		"of": maxi(1, int(_arg(args, "--of", "1"))),
		"fight_backend": _arg(args, "--fight-backend", ""),
	}


## Public entry point invoked by `AppBootstrap` (and `-s` fallback); returns the process exit code.
static func run_from_args(args: PackedStringArray) -> int:
	return _run(args)


static func _read(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var v: Variant = f.get_var(false)
	f.close()
	return v


## Writes [param v] to [param path] through a temporary file and a rename, so the reader never sees half a file.
## Verifies FileAccess.store_var() bool return (Godot 4.4+), flush(), get_error() == OK, and cleans up .tmp on failure.
static func _write(path: String, v: Variant) -> bool:
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var stored: bool = f.store_var(v, false)
	f.flush()
	var ferr: int = f.get_error()
	f.close()
	if not stored or ferr != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return false
	return true


## Runs the worker; returns the exit code (0 when it quit as asked, 3 when batch dir/file missing,
## [constant EXIT_BACKEND_UNAVAILABLE] when the requested native backend is unavailable).
static func _run(args: PackedStringArray) -> int:
	var parsed: Dictionary = parse_args(args)
	var backend_kind: FightBackend.Kind = FightBackend.resolved()
	var arg_backend: String = str(parsed.get("fight_backend", ""))
	var arg_kind: int = FightBackend.parse_kind(arg_backend) if arg_backend != "" else -1
	var wants_native: bool = (arg_kind == int(FightBackend.Kind.NATIVE)) if arg_kind >= 0 else (backend_kind == FightBackend.Kind.NATIVE)
	if wants_native and not FightBackend.is_native_available():
		push_error("RatingWorker: native fight backend requested but native fight GDExtension is not available")
		return EXIT_BACKEND_UNAVAILABLE
	var dir: String = str(parsed.dir)
	var slice: int = int(parsed.slice)
	var of: int = int(parsed.of)
	if dir == "":
		return 3
	var t0: int = Time.get_ticks_usec()
	var batch: Variant = _read(dir.path_join("batch.bin"))
	if not (batch is Dictionary):
		return 3
	var files: Variant = _read(str(batch.get("data_file", "")))
	if not (files is Dictionary) or DataRegistry.validate_json_value(files, "data.bin") != "":
		return 5
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	gd.freeze()
	var rs := RatingService.new(gd, WorldDB.new())
	var builds: Dictionary = batch.get("builds", {})
	var idle_ms: int = int(float(batch.get("idle_s", 120.0)) * 1000.0)
	var profiles: Dictionary = {}
	var load_s: float = (Time.get_ticks_usec() - t0) / 1e6
	var k: int = 1
	var waited: int = 0
	while true:
		if FileAccess.file_exists(dir.path_join("quit")):
			return 0
		var job_path: String = dir.path_join("job_%d.bin" % k)
		if not FileAccess.file_exists(job_path):
			OS.delay_msec(2)
			waited += 2
			if waited > idle_ms:
				return 7
			continue
		waited = 0
		var job: Variant = _read(job_path)
		if not (job is Dictionary):
			return 8
		var t1: int = Time.get_ticks_usec()
		var tasks: Array = job.get("tasks", [])
		var out: Dictionary = {}
		for i in range(slice, tasks.size(), of):
			var t: Array = tasks[i]
			var op: String = str(t[0])
			if op == "p":
				var p: FighterProfile = _profile(str(t[1]), builds, profiles, gd)
				if p == null:
					continue
				var counts: Dictionary = Dictionary(t[6]).duplicate()
				var res: Dictionary = rs.panel_core(p, int(t[2]), str(t[1]), bool(t[3]), int(t[4]), bool(t[5]), counts, int(t[7]), int(t[8]))
				out[i] = [res, counts]
			elif op == "m":
				var ma: FighterProfile = _profile(str(t[1]), builds, profiles, gd)
				var mb: FighterProfile = _profile(str(t[2]), builds, profiles, gd)
				if ma == null or mb == null:
					continue
				out[i] = rs.mirror_duel(ma, mb, int(t[3]), bool(t[4]))
			else:
				var a: FighterProfile = _profile(str(t[1]), builds, profiles, gd)
				var b: FighterProfile = _profile(str(t[2]), builds, profiles, gd)
				if a == null or b == null:
					continue
				out[i] = rs.fight_score(a, b, int(t[3]), true)
		if not _write(dir.path_join("out_%d_%d.bin" % [k, slice]), {"results": out, "load_s": load_s, "work_s": (Time.get_ticks_usec() - t1) / 1e6}):
			return 6
		load_s = 0.0
		k += 1
	return 0


static func _profile(id: String, builds: Dictionary, cache: Dictionary, gd: GameData) -> FighterProfile:
	if not cache.has(id):
		if not builds.has(id):
			cache[id] = null
		else:
			var bd: Dictionary = builds[id]
			if bd.has("diagram"):
				var clean: Dictionary = bd.duplicate()
				var pay: Variant = clean.get("diagram", null)
				clean.erase("diagram")
				var p: FighterProfile = FighterCompiler.from_build_file(clean, gd)
				if p != null and pay is Dictionary:
					Diagrams.apply_payload(gd, p, pay as Dictionary)
				cache[id] = p
			else:
				cache[id] = FighterCompiler.from_build_file(bd, gd)
	return cache[id]
