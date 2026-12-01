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
## Worker processes always pass threads = 1 to native batch calls to prevent N^2 thread oversubscription.
const WORKER_NATIVE_THREADS := 1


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
## [constant EXIT_BACKEND_UNAVAILABLE] when the native fight runtime is unavailable or a retired backend is requested).
static func _run(args: PackedStringArray) -> int:
	var parsed: Dictionary = parse_args(args)
	var arg_backend: String = str(parsed.get("fight_backend", "")).strip_edges().to_lower()
	if arg_backend == "gdscript":
		push_error("RatingWorker: --fight-backend=gdscript has been retired; only native FightCore is supported")
		return EXIT_BACKEND_UNAVAILABLE
	if not FightBackend.is_native_available():
		push_error("RatingWorker: FightCore GDExtension is not loaded; native combat runtime is required")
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
		# Group homogeneous slice work into single-threaded native batch calls (threads = 1, zero N^2 oversubscription).
		var pair_indices: Array[int] = []
		var pair_a: Array = []
		var pair_b: Array = []
		var pair_seeds := PackedInt64Array()
		var pair_as_a := PackedByteArray()
		var mirror_indices: Array[int] = []
		var mirror_a: Array = []
		var mirror_b: Array = []
		var mirror_seeds := PackedInt64Array()
		var mirror_swaps := PackedByteArray()
		for i in range(slice, tasks.size(), of):
			var t: Array = tasks[i]
			var op: String = str(t[0])
			if op == "p":
				var p: RefCounted = _compile_profile(str(t[1]), builds, profiles, gd)
				if p == null:
					continue
				var counts: Dictionary = Dictionary(t[6]).duplicate()
				var p_jobs: Array = [{
					"profile": p,
					"id": str(t[1]),
					"realm": int(t[2]),
					"warm": bool(t[3]),
					"start_k": int(t[4]),
					"coarse": bool(t[5]),
					"counts": counts,
				}]
				var p_out: Array = FightBackend.run_panels_batch(p_jobs, rs.ladder, rs._knobs, int(t[7]), int(t[8]),
						rs._k, WORKER_NATIVE_THREADS)
				if p_out.size() == 1 and p_out[0] is Dictionary and not (p_out[0] as Dictionary).is_empty():
					var pd: Dictionary = p_out[0] as Dictionary
					out[i] = [pd["result"], pd["counts"]]
				else:
					var res: Dictionary = rs.panel_core(p, int(t[2]), str(t[1]), bool(t[3]), int(t[4]), bool(t[5]), counts, int(t[7]), int(t[8]))
					out[i] = [res, counts]
			elif op == "m":
				var ma: RefCounted = _compile_profile(str(t[1]), builds, profiles, gd)
				var mb: RefCounted = _compile_profile(str(t[2]), builds, profiles, gd)
				if ma == null or mb == null:
					continue
				mirror_indices.append(i)
				mirror_a.append(ma)
				mirror_b.append(mb)
				mirror_seeds.append(int(t[3]))
				mirror_swaps.append(1 if bool(t[4]) else 0)
			else:
				var a: RefCounted = _compile_profile(str(t[1]), builds, profiles, gd)
				var b: RefCounted = _compile_profile(str(t[2]), builds, profiles, gd)
				if a == null or b == null:
					continue
				pair_indices.append(i)
				pair_a.append(a)
				pair_b.append(b)
				pair_seeds.append(int(t[3]))
				pair_as_a.append(1)
		if not pair_indices.is_empty():
			var scores: PackedFloat64Array = FightBackend.run_pairs_batch(pair_a, pair_b, pair_seeds, pair_as_a,
					rs._k, WORKER_NATIVE_THREADS)
			for j in pair_indices.size():
				if j < scores.size() and scores[j] >= 0.0:
					out[pair_indices[j]] = scores[j]
		if not mirror_indices.is_empty():
			var mres: Dictionary = FightBackend.run_mirrors_batch(mirror_a, mirror_b, mirror_seeds, mirror_swaps,
					rs._k, WORKER_NATIVE_THREADS)
			var wcs: PackedByteArray = mres.get("win_codes", PackedByteArray())
			var ahp: PackedFloat64Array = mres.get("a_hp_frac", PackedFloat64Array())
			var bhp: PackedFloat64Array = mres.get("b_hp_frac", PackedFloat64Array())
			for j in mirror_indices.size():
				if j < wcs.size() and wcs[j] != 255:
					var wc_str: String = "A" if wcs[j] == 0 else ("B" if wcs[j] == 1 else "D")
					out[mirror_indices[j]] = [wc_str, ahp[j], bhp[j]]
		if not _write(dir.path_join("out_%d_%d.bin" % [k, slice]), {"results": out, "load_s": load_s, "work_s": (Time.get_ticks_usec() - t1) / 1e6}):
			return 6
		load_s = 0.0
		k += 1
	return 0


static func _compile_profile(id: String, builds: Dictionary, cache: Dictionary, gd: GameData) -> RefCounted:
	if not cache.has(id):
		if not builds.has(id):
			cache[id] = null
		else:
			var bd: Dictionary = builds[id]
			if FightBackend.get_core() != null:
				var errs: Array = []
				cache[id] = FightBackend.compile_build_file(gd, bd, errs)
			else:
				cache[id] = _compile_profile_gd(bd, gd)
	return cache[id]


static func _compile_profile_gd(bd: Dictionary, gd: GameData) -> FighterProfile:
	if bd.has("diagram"):
		var clean: Dictionary = bd.duplicate()
		var pay: Variant = clean.get("diagram", null)
		clean.erase("diagram")
		var p: FighterProfile = FighterCompiler.from_build_file(clean, gd)
		if p != null and pay is Dictionary:
			Diagrams.apply_payload(gd, p, pay as Dictionary)
		return p
	return FighterCompiler.from_build_file(bd, gd)


static func _profile(id: String, builds: Dictionary, cache: Dictionary, gd: GameData) -> FighterProfile:
	if not cache.has(id):
		if not builds.has(id):
			cache[id] = null
		else:
			cache[id] = _compile_profile_gd(builds[id], gd)
	return cache[id]
