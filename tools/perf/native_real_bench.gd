extends SceneTree
## Real-NPC benchmark and full library/NPC/fixture pack+run soak harness for the native C++ fight core
## (ADR-0015 Stage 1 cutover: native FightCore is the sole Godot combat runtime).
##
## Matches the 2026-11-30 real same-realm NPC benchmark methodology (`WorldBuilder` +
## `BuildGenerator` + `FighterCompiler.compile`, world seed 4242, pick seed 77) while
## guaranteeing representation across all 5 realms (0..4).
##
## Reaches the GDExtension exclusively via `ClassDB` and dynamically loaded adapter scripts
## (`FightBackend`, `NativeFightPack`, `NativeFightUnpack`), never naming `FightCore`,
## `NativeConstants`, or `NativeProfile` as static GDScript types.
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/perf/native_real_bench.gd -- \
##       [--mode=bench|soak|all] [--fights=N] [--seed=20261201] [--out=<path>]

const BACKEND_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/fight_backend.gd"
const PACK_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/native_pack.gd"
const UNPACK_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/native_unpack.gd"

const EXPECTED_DIR := "res://tests/parity/expected/"
const COMPILE_CASES_PATH := "res://tests/parity/compile/compile_cases.json"

const DEFAULT_MODE := "bench"
const DEFAULT_BENCH_FIGHTS := 300
const DEFAULT_SEED := 20261201
const DEFAULT_WORLD_SEED := 4242
const DEFAULT_PICK_SEED := 77
const DEFAULT_COHORT_SIZE := 300

const ADR_TARGET_MS := 4.80
const BASELINE_2026_11_30_MS := 235.99

const VALID_MODES: PackedStringArray = ["bench", "soak", "all"]

var _mode: String = DEFAULT_MODE
var _fights_override: int = -1
var _seed: int = DEFAULT_SEED
var _world_seed: int = DEFAULT_WORLD_SEED
var _cohort_size: int = DEFAULT_COHORT_SIZE
var _out_path: String = ""

var _backend_script: Script = null
var _pack_script: Script = null
var _unpack_script: Script = null

var _core: Object = null
var _gd: GameData = null
var _tree: DaoDoTree = null
var _db: WorldDB = null
var _k: CombatConstants = null
var _nk: Object = null
var _empty_setup: Dictionary = {}

var _npc_profiles: Array[FighterProfile] = []
var _npc_ids: PackedStringArray = PackedStringArray()
var _npc_by_realm: Dictionary = {}
var _npc_handles: Array = []

var _report_lines: PackedStringArray = PackedStringArray()
var _summary_rows: Array[Dictionary] = []
var _had_failure: bool = false


func _init() -> void:
	var parse_err: String = _parse_args(OS.get_cmdline_user_args())
	if parse_err != "":
		printerr("ERROR: %s" % parse_err)
		_print_usage()
		quit(1)
		return

	var bench_n: int = _fights_override if _fights_override > 0 else DEFAULT_BENCH_FIGHTS

	_log("========================================================================")
	_log("Native FightCore Real-NPC Bench & Soak (ADR-0015)")
	_log("  mode=%s  bench_fights=%d  seed=%d  world_seed=%d" % [
		_mode, bench_n, _seed, _world_seed])
	_log("========================================================================")

	if not _load_adapter_scripts():
		_finish()
		return
	if not _init_game_data():
		_finish()
		return
	if not _init_native_core():
		_finish()
		return

	if not _build_npc_cohort():
		_finish()
		return

	if _mode == "soak" or _mode == "all":
		_run_soak_mode()
	if _mode == "bench" or _mode == "all":
		_run_bench_mode(bench_n)

	_finish()


## Parses user CLI flags from [param args]. Returns an error string or "".
func _parse_args(args: PackedStringArray) -> String:
	for raw in args:
		var a: String = raw.strip_edges()
		if a == "" or a == "--":
			continue
		if a.begins_with("--mode="):
			_mode = a.substr(7).to_lower()
			if not VALID_MODES.has(_mode):
				return "invalid --mode value: '%s' (expected %s)" % [_mode, "|".join(VALID_MODES)]
		elif a.begins_with("--fights="):
			var v: String = a.substr(9)
			if not v.is_valid_int() or int(v) < 1:
				return "invalid --fights value: '%s' (expected >= 1)" % v
			_fights_override = int(v)
		elif a.begins_with("--seed="):
			var v: String = a.substr(7)
			if not v.is_valid_int():
				return "invalid --seed value: '%s'" % v
			_seed = int(v)
		elif a.begins_with("--world-seed="):
			var v: String = a.substr(13)
			if not v.is_valid_int():
				return "invalid --world-seed value: '%s'" % v
			_world_seed = int(v)
		elif a.begins_with("--cohort-size="):
			var v: String = a.substr(14)
			if not v.is_valid_int() or int(v) < 10:
				return "invalid --cohort-size value: '%s' (expected >= 10)" % v
			_cohort_size = int(v)
		elif a.begins_with("--out="):
			_out_path = a.substr(6).strip_edges()
		elif a.begins_with("--fight-backend="):
			# Allowed pass-through flag read by FightBackend.resolved() if supplied.
			continue
		else:
			return "unknown argument: '%s'" % a
	return ""


func _print_usage() -> void:
	print("Usage: godot --headless --path . -s res://tools/perf/native_real_bench.gd -- \\")
	print("       [--mode=bench|soak|all] [--fights=N] [--seed=20261201] [--out=<path>]")


## Appends [param line] to stdout and the report output buffer.
func _log(line: String) -> void:
	print(line)
	_report_lines.append(line)


func _record(section: String, status: String, detail: String) -> void:
	_summary_rows.append({"section": section, "status": status, "detail": detail})
	if status == "FAIL":
		_had_failure = true


func _finish() -> void:
	_log("")
	_log("========================================================================")
	_log("SUMMARY  (mode=%s)" % _mode)
	_log("------------------------------------------------------------------------")
	_log("%-24s | %-6s | %s" % ["CHECK", "STATUS", "DETAILS"])
	_log("------------------------------------------------------------------------")
	for row in _summary_rows:
		_log("%-24s | %-6s | %s" % [str(row["section"]), str(row["status"]), str(row["detail"])])
	_log("------------------------------------------------------------------------")
	_log("OVERALL: %s" % ("FAIL" if _had_failure else "PASS"))
	_log("========================================================================")

	if _out_path != "":
		_write_report(_out_path)
	quit(1 if _had_failure else 0)


func _write_report(raw_path: String) -> void:
	var target: String = ProjectSettings.globalize_path(raw_path) if raw_path.begins_with("res://") or raw_path.begins_with("user://") else raw_path
	var parent_dir: String = target.get_base_dir()
	if parent_dir != "":
		DirAccess.make_dir_recursive_absolute(parent_dir)
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		printerr("ERROR: failed to write report to %s (err=%d)" % [target, FileAccess.get_open_error()])
		_had_failure = true
		return
	f.store_string("\n".join(_report_lines) + "\n")
	f.close()
	print("Report written to: %s" % target)


# ==============================================================================
# Initialization: adapters, GameData, native FightCore, real NPC world cohort
# ==============================================================================

func _load_adapter_scripts() -> bool:
	var lb: Variant = load(BACKEND_SCRIPT_PATH)
	var lp: Variant = load(PACK_SCRIPT_PATH)
	var lu: Variant = load(UNPACK_SCRIPT_PATH)
	if not (lb is Script) or not (lb as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % BACKEND_SCRIPT_PATH)
		return false
	if not (lp is Script) or not (lp as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % PACK_SCRIPT_PATH)
		return false
	if not (lu is Script) or not (lu as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % UNPACK_SCRIPT_PATH)
		return false
	_backend_script = lb as Script
	_pack_script = lp as Script
	_unpack_script = lu as Script
	return true


func _backend_kind(key: String, default_val: int) -> int:
	if _backend_script != null:
		var cmap: Dictionary = _backend_script.get_script_constant_map()
		var kind_enum: Variant = cmap.get("Kind", null)
		if kind_enum is Dictionary and (kind_enum as Dictionary).has(key):
			return int((kind_enum as Dictionary)[key])
	return default_val


func _init_game_data() -> bool:
	var t0: int = Time.get_ticks_usec()
	_gd = GameData.load_from("res://assets/data")
	if _gd == null or not _gd.registry.errors.is_empty():
		var errs: String = "null" if _gd == null else "; ".join(_gd.registry.errors)
		_record("game_data", "FAIL", "GameData.load_from failed: %s" % errs)
		return false
	if _gd.registry.has_file("combat_rankings"):
		_gd.file("combat_rankings")["enabled"] = false
	_gd.freeze()
	_k = CombatConstants.from_game_data(_gd)
	if _k == null or not _k.errors.is_empty():
		var kerr: String = "null" if _k == null else "; ".join(_k.errors)
		_record("constants", "FAIL", "CombatConstants.from_game_data failed: %s" % kerr)
		return false
	_tree = DaoDoTree.load_map(_gd)
	var load_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_log("[init] GameData + CombatConstants + DaoDoTree loaded in %.1f ms" % load_ms)
	return true


func _init_native_core() -> bool:
	var class_exists: bool = ClassDB.class_exists(&"FightCore")
	var avail: bool = bool(_backend_script.call(&"is_native_available"))
	if not class_exists or not avail:
		_record("native_core", "FAIL", "FightCore GDExtension not loaded (ClassDB=%s, avail=%s)" % [
			str(class_exists), str(avail)])
		return false
	var core_var: Variant = _backend_script.call(&"get_core")
	if not (core_var is Object) or core_var == null:
		_record("native_core", "FAIL", "FightBackend.get_core() returned null")
		return false
	_core = core_var as Object
	var is_dbg: bool = bool(_core.call(&"is_debug_build")) if _core.has_method(&"is_debug_build") else false
	var s_var: Variant = _pack_script.call(&"setup_to_dict", {})
	_empty_setup = s_var as Dictionary if s_var is Dictionary else {}
	_nk = _pack_script.call(&"pack_constants_cached", _core, _k)
	if _nk == null:
		_record("native_core", "FAIL", "NativeFightPack.pack_constants_cached returned null")
		return false
	var nk_err: String = str(_nk.call(&"get_error"))
	if nk_err != "":
		_record("native_core", "FAIL", "NativeConstants error: %s" % nk_err)
		return false
	_log("[init] FightCore registered=true  is_debug_build=%s  FightProbe=%s" % [
		str(is_dbg), str(ClassDB.class_exists(&"FightProbe"))])
	return true


## Generates the seeded world (WorldBuilder, world_seed=4242) and compiles real NPC profiles
## via FighterCompiler.compile() across all 5 realms (0..4).
func _build_npc_cohort() -> bool:
	var t_world0: int = Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = _world_seed
	var builder := WorldBuilder.new(_gd, _tree)
	_db = builder.generate(rng, str(_world_seed))
	if not builder.errors.is_empty():
		_record("world_build", "FAIL", "WorldBuilder errors: %s" % "; ".join(builder.errors))
		return false
	var world_ms: float = float(Time.get_ticks_usec() - t_world0) / 1000.0

	var t_comp0: int = Time.get_ticks_usec()
	var bg := BuildGenerator.new(_gd, _tree, _db)
	_npc_profiles.clear()
	_npc_ids = PackedStringArray()
	_npc_by_realm.clear()
	for r in 5:
		_npc_by_realm[r] = []

	var seen_pids: Dictionary = {}
	var compile_errors: int = 0
	var all_people: Array = _db.all("people")

	# Pass 1: first _cohort_size living non-player NPCs (matches fight_rate_probe.gd baseline).
	for rec in all_people:
		if _npc_profiles.size() >= _cohort_size:
			break
		if not bool(rec.get("alive", true)) or bool(rec.get("is_player", false)):
			continue
		var pid: String = str(rec.get("id", ""))
		if pid == "" or seen_pids.has(pid):
			continue
		var c := Character.from_dict(rec)
		var report: Array = []
		var errs: Array = []
		var p: FighterProfile = FighterCompiler.compile(c, _gd, _db, bg.sheet_of(c), report, errs)
		if p == null or not errs.is_empty():
			compile_errors += 1
			continue
		seen_pids[pid] = true
		var idx: int = _npc_profiles.size()
		_npc_profiles.append(p)
		_npc_ids.append(pid)
		var r_idx: int = clampi(p.realm, 0, 4)
		(_npc_by_realm[r_idx] as Array).append(idx)

	# Pass 2: guarantee every realm 0..4 with living NPCs has at least 2 compiled fighters.
	var missing_realms: Dictionary = {}
	for r in 5:
		if (_npc_by_realm[r] as Array).size() < 2:
			missing_realms[r] = true
	if not missing_realms.is_empty():
		for rec in all_people:
			if missing_realms.is_empty():
				break
			if not bool(rec.get("alive", true)) or bool(rec.get("is_player", false)):
				continue
			var r_rec: int = clampi(int(rec.get("realm_index", 0)), 0, 4)
			if not missing_realms.has(r_rec):
				continue
			var pid: String = str(rec.get("id", ""))
			if pid == "" or seen_pids.has(pid):
				continue
			var c := Character.from_dict(rec)
			var report: Array = []
			var errs: Array = []
			var p: FighterProfile = FighterCompiler.compile(c, _gd, _db, bg.sheet_of(c), report, errs)
			if p == null or not errs.is_empty():
				compile_errors += 1
				continue
			seen_pids[pid] = true
			var idx: int = _npc_profiles.size()
			_npc_profiles.append(p)
			_npc_ids.append(pid)
			var r_idx: int = clampi(p.realm, 0, 4)
			(_npc_by_realm[r_idx] as Array).append(idx)
			if (_npc_by_realm[r_idx] as Array).size() >= 2:
				missing_realms.erase(r_idx)

	var comp_ms: float = float(Time.get_ticks_usec() - t_comp0) / 1000.0
	var realm_counts: PackedStringArray = PackedStringArray()
	var usable_realms: int = 0
	for r in 5:
		var cnt: int = (_npc_by_realm[r] as Array).size()
		realm_counts.append("R%d=%d" % [r, cnt])
		if cnt >= 2:
			usable_realms += 1

	_log("[cohort] World built in %.1f ms (%d people) | Compiled %d NPCs in %.1f ms (%s, compile_errors=%d)" % [
		world_ms, all_people.size(), _npc_profiles.size(), comp_ms, ", ".join(realm_counts), compile_errors])

	if _npc_profiles.size() < 2 or usable_realms == 0:
		_record("cohort", "FAIL", "insufficient compiled NPCs (%d total, %d usable realms)" % [
			_npc_profiles.size(), usable_realms])
		return false
	if compile_errors > 0:
		_record("cohort", "FAIL", "%d FighterCompiler.compile() errors on real NPCs" % compile_errors)
		return false
	return true


## Builds [param count] deterministic same-realm NPC pairs across all realms 0..4 with >= 2 NPCs
## (pick_seed=77 matching fight_rate_probe.gd, avoiding self-mirrors when pool >= 2).
func _build_npc_schedule(count: int) -> Array[Dictionary]:
	var realms: Array[int] = []
	for r in 5:
		if (_npc_by_realm[r] as Array).size() >= 2:
			realms.append(r)
	var pick := RandomNumberGenerator.new()
	pick.seed = DEFAULT_PICK_SEED
	var schedule: Array[Dictionary] = []
	schedule.resize(count)
	for i in count:
		var realm: int = realms[pick.randi_range(0, realms.size() - 1)]
		var pool: Array = _npc_by_realm[realm] as Array
		var pos_a: int = pick.randi_range(0, pool.size() - 1)
		var pos_b: int = pick.randi_range(0, pool.size() - 2)
		if pos_b >= pos_a:
			pos_b += 1
		schedule[i] = {
			"realm": realm,
			"ia": int(pool[pos_a]),
			"ib": int(pool[pos_b]),
			"seed": _seed + i,
		}
	return schedule


## Packs CombatConstants and all compiled NPC profiles once, measuring one-time pack timing.
## Returns {"ok": bool, "pack_k_ms": float, "pack_p_ms": float, "refusals": int, "first_err": String}.
func _pack_npc_cohort_fresh() -> Dictionary:
	_pack_script.call(&"clear_caches")

	var t_k0: int = Time.get_ticks_usec()
	_nk = _pack_script.call(&"pack_constants_cached", _core, _k)
	var pack_k_ms: float = float(Time.get_ticks_usec() - t_k0) / 1000.0
	if _nk == null:
		return {"ok": false, "pack_k_ms": pack_k_ms, "pack_p_ms": 0.0, "refusals": 1, "first_err": "pack_constants returned null"}
	var kerr: String = str(_nk.call(&"get_error"))
	if kerr != "":
		return {"ok": false, "pack_k_ms": pack_k_ms, "pack_p_ms": 0.0, "refusals": 1, "first_err": "pack_constants: %s" % kerr}

	_npc_handles.clear()
	_npc_handles.resize(_npc_profiles.size())
	var refusals: int = 0
	var first_err: String = ""
	var t_p0: int = Time.get_ticks_usec()
	for i in _npc_profiles.size():
		var pr: Dictionary = _pack_script.call(&"pack_profile_cached", _core, _nk, _k, _npc_profiles[i]) as Dictionary
		if not bool(pr.get("ok", false)):
			refusals += 1
			if first_err == "":
				first_err = "%s (R%d): %s" % [_npc_ids[i], _npc_profiles[i].realm, str(pr.get("reason", "unknown"))]
			_npc_handles[i] = null
		else:
			_npc_handles[i] = pr["handle"]
	var pack_p_ms: float = float(Time.get_ticks_usec() - t_p0) / 1000.0
	return {
		"ok": refusals == 0,
		"pack_k_ms": pack_k_ms,
		"pack_p_ms": pack_p_ms,
		"refusals": refusals,
		"first_err": first_err,
	}


# ==============================================================================
# MODE: bench (real same-realm NPC speedup measurement)
# ==============================================================================

func _run_bench_mode(n_fights: int) -> void:
	_log("")
	_log("--- [bench] Real same-realm NPC benchmark (%d fights, COIN order, log off) ---" % n_fights)

	var pack_info: Dictionary = _pack_npc_cohort_fresh()
	var pack_k_ms: float = float(pack_info["pack_k_ms"])
	var pack_p_ms: float = float(pack_info["pack_p_ms"])
	var pack_total_ms: float = pack_k_ms + pack_p_ms
	var pack_per_us: float = (pack_p_ms * 1000.0) / maxf(1.0, float(_npc_profiles.size()))
	_log("[pack] One-time pack (excluded from fight loop per ADR-0015):")
	_log("       CombatConstants: %.3f ms  |  %d NPC profiles: %.3f ms (%.1f us/profile)  |  Total: %.3f ms  |  Refusals: %d" % [
		pack_k_ms, _npc_profiles.size(), pack_p_ms, pack_per_us, pack_total_ms, int(pack_info["refusals"])])
	if not bool(pack_info["ok"]):
		_record("bench", "FAIL", "%d NPC pack refusals; first: %s" % [
			int(pack_info["refusals"]), str(pack_info["first_err"])])
		return

	var schedule: Array[Dictionary] = _build_npc_schedule(n_fights)
	var kind_native: int = _backend_kind("NATIVE", 1)

	# Warm-up (not timed).
	var nat_warm: int = mini(20, n_fights)
	for i in nat_warm:
		var m: Dictionary = schedule[i]
		_core.call(&"run", _npc_handles[int(m["ia"])], _npc_handles[int(m["ib"])], _nk, int(m["seed"]), false, _empty_setup, false)
		_backend_script.call(&"run", _npc_profiles[int(m["ia"])], _npc_profiles[int(m["ib"])], _k, int(m["seed"]), Fight.Order.COIN, {}, false, kind_native)

	# Pass 1: Native raw FightCore.run(...) (includes packed result Dictionary)
	var raw_samples := PackedFloat64Array()
	raw_samples.resize(n_fights)
	var raw_errors: int = 0
	var t_raw_all0: int = Time.get_ticks_usec()
	for i in n_fights:
		var m: Dictionary = schedule[i]
		var na: Object = _npc_handles[int(m["ia"])] as Object
		var nb: Object = _npc_handles[int(m["ib"])] as Object
		var fseed: int = int(m["seed"])
		var t0: int = Time.get_ticks_usec()
		var rv: Variant = _core.call(&"run", na, nb, _nk, fseed, false, _empty_setup, false)
		raw_samples[i] = float(Time.get_ticks_usec() - t0) / 1000.0
		if not (rv is Dictionary) or str((rv as Dictionary).get("error", "")) != "":
			raw_errors += 1
	var raw_total_ms: float = float(Time.get_ticks_usec() - t_raw_all0) / 1000.0

	# Pass 2: Native full FightBackend.run(..., Kind.NATIVE) (includes cache lookup + NativeFightUnpack)
	var full_samples := PackedFloat64Array()
	full_samples.resize(n_fights)
	var full_errors: int = 0
	var t_full_all0: int = Time.get_ticks_usec()
	for i in n_fights:
		var m: Dictionary = schedule[i]
		var a: FighterProfile = _npc_profiles[int(m["ia"])]
		var b: FighterProfile = _npc_profiles[int(m["ib"])]
		var fseed: int = int(m["seed"])
		var t0: int = Time.get_ticks_usec()
		var fr: Variant = _backend_script.call(&"run", a, b, _k, fseed, Fight.Order.COIN, {}, false, kind_native)
		full_samples[i] = float(Time.get_ticks_usec() - t0) / 1000.0
		if not (fr is FightResult) or fr == null:
			full_errors += 1
	var full_total_ms: float = float(Time.get_ticks_usec() - t_full_all0) / 1000.0

	var raw_st: Dictionary = _sample_stats(raw_samples)
	var full_st: Dictionary = _sample_stats(full_samples)

	var raw_mean: float = raw_total_ms / float(n_fights)
	var full_mean: float = full_total_ms / float(n_fights)
	var unpack_overhead_ms: float = full_mean - raw_mean

	_log("")
	_log("%-28s | %10s | %9s | %9s | %9s | %9s" % [
		"BACKEND", "TOTAL ms", "MEAN ms", "P50 ms", "P95 ms", "MAX ms"])
	_log("---------------------------------------------------------------------------------------")
	_log("%-28s | %10.2f | %9.4f | %9.4f | %9.4f | %9.4f" % [
		"Native raw FightCore.run()", raw_total_ms, raw_mean, float(raw_st["p50"]), float(raw_st["p95"]), float(raw_st["max"])])
	_log("%-28s | %10.2f | %9.4f | %9.4f | %9.4f | %9.4f" % [
		"Native full FightBackend", full_total_ms, full_mean, float(full_st["p50"]), float(full_st["p95"]), float(full_st["max"])])
	_log("---------------------------------------------------------------------------------------")
	_log("Unpack+cache overhead: %.4f ms/fight  |  vs 2026-11-30 baseline (%.2f ms): %.1fx" % [
		unpack_overhead_ms, BASELINE_2026_11_30_MS, BASELINE_2026_11_30_MS / maxf(full_mean, 1e-9)])
	_log("ADR-0015 bar: <= %.2f ms/fight (full FightBackend.run = %.4f ms/fight)" % [ADR_TARGET_MS, full_mean])

	if raw_errors > 0 or full_errors > 0:
		_record("bench", "FAIL", "native run errors: raw=%d full=%d" % [raw_errors, full_errors])
	elif full_mean > ADR_TARGET_MS:
		_record("bench", "FAIL", "full=%.4fms > %.2fms ADR-0015 bar; raw=%.4fms; pack=%.1fms" % [
			full_mean, ADR_TARGET_MS, raw_mean, pack_total_ms])
	else:
		_record("bench", "PASS", "raw=%.4fms full=%.4fms (<= %.2fms bar) pack=%.1fms" % [
			raw_mean, full_mean, ADR_TARGET_MS, pack_total_ms])


static func _sample_stats(samples: PackedFloat64Array) -> Dictionary:
	if samples.is_empty():
		return {"mean": 0.0, "p50": 0.0, "p95": 0.0, "min": 0.0, "max": 0.0}
	var sorted: Array = []
	sorted.resize(samples.size())
	var sum: float = 0.0
	for i in samples.size():
		var v: float = samples[i]
		sorted[i] = v
		sum += v
	sorted.sort()
	var n: int = sorted.size()
	var mid: int = n >> 1
	var p50: float = float(sorted[mid]) if (n % 2 == 1) else 0.5 * (float(sorted[mid - 1]) + float(sorted[mid]))
	var p95_idx: int = clampi(int(ceil(0.95 * float(n))) - 1, 0, n - 1)
	return {
		"mean": sum / float(n),
		"p50": p50,
		"p95": float(sorted[p95_idx]),
		"min": float(sorted[0]),
		"max": float(sorted[n - 1]),
	}


# ==============================================================================
# Fixture loading helpers (shared by soak mode)
# ==============================================================================

func _read_expected_fixture(fixture_name: String) -> Dictionary:
	var path: String = EXPECTED_DIR + fixture_name + ".json"
	if not FileAccess.file_exists(path):
		return {"_error": "expected fixture missing: %s" % path}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {"_error": "invalid JSON in %s" % path}
	return parsed as Dictionary


func _load_fixture_profiles(fixture_name: String) -> Dictionary:
	var doc: Dictionary = _read_expected_fixture(fixture_name)
	if doc.has("_error"):
		return {"ok": false, "error": str(doc["_error"])}
	var loader := FighterProfileLoader.new(_k)
	var a: FighterProfile = loader.from_sim_build(doc.get("a", {}) as Dictionary, fixture_name + ".a")
	var b: FighterProfile = loader.from_sim_build(doc.get("b", {}) as Dictionary, fixture_name + ".b")
	if not loader.errors.is_empty():
		return {"ok": false, "error": "loader errors: %s" % "; ".join(loader.errors)}
	return {"ok": true, "a": a, "b": b}


# ==============================================================================
# MODE: soak (full fixtures + NPC cohort + library/reference/ladder pack & fight)
# ==============================================================================

func _soak_pack_and_fight(label: String, a: FighterProfile, b: FighterProfile, fseed: int,
		stats: Dictionary) -> void:
	var pa: Dictionary = _pack_script.call(&"pack_profile_cached", _core, _nk, _k, a) as Dictionary
	if not bool(pa.get("ok", false)):
		stats["refusals"] = int(stats["refusals"]) + 1
		if (stats["errors"] as Array).size() < 20:
			(stats["errors"] as Array).append("%s (A): pack refused: %s" % [label, str(pa.get("reason", "unknown"))])
		return
	stats["packed"] = int(stats["packed"]) + 1

	var nb_handle: Object = pa["handle"] as Object
	if b != a:
		var pb: Dictionary = _pack_script.call(&"pack_profile_cached", _core, _nk, _k, b) as Dictionary
		if not bool(pb.get("ok", false)):
			stats["refusals"] = int(stats["refusals"]) + 1
			if (stats["errors"] as Array).size() < 20:
				(stats["errors"] as Array).append("%s (B): pack refused: %s" % [label, str(pb.get("reason", "unknown"))])
			return
		stats["packed"] = int(stats["packed"]) + 1
		nb_handle = pb["handle"] as Object

	var raw_var: Variant = _core.call(&"run", pa["handle"], nb_handle, _nk, fseed, false, _empty_setup, false)
	if not (raw_var is Dictionary):
		stats["fight_errors"] = int(stats["fight_errors"]) + 1
		if (stats["errors"] as Array).size() < 20:
			(stats["errors"] as Array).append("%s: FightCore.run returned non-Dictionary" % label)
		return
	var raw: Dictionary = raw_var as Dictionary
	if str(raw.get("error", "")) != "":
		stats["fight_errors"] = int(stats["fight_errors"]) + 1
		if (stats["errors"] as Array).size() < 20:
			(stats["errors"] as Array).append("%s: FightCore.run error: %s" % [label, str(raw["error"])])
		return
	var unpacked: FightResult = _unpack_script.call(&"to_fight_result", raw, a, b) as FightResult
	if unpacked == null or unpacked.a_end == null or unpacked.b_end == null:
		stats["fight_errors"] = int(stats["fight_errors"]) + 1
		if (stats["errors"] as Array).size() < 20:
			(stats["errors"] as Array).append("%s: NativeFightUnpack returned invalid FightResult" % label)
		return
	stats["fights"] = int(stats["fights"]) + 1


func _run_soak_mode() -> void:
	_log("")
	_log("--- [soak] Full pack + fight soak across all fixtures, real NPC cohort, and library builds ---")

	var stats: Dictionary = {
		"packed": 0,
		"refusals": 0,
		"fights": 0,
		"fight_errors": 0,
		"compile_errors": 0,
		"errors": [],
	}

	# Corpus 1: All parity expected fixtures (62 fixtures, both sides = 124 profiles).
	var fixture_files: Array = []
	for file in DirAccess.get_files_at(EXPECTED_DIR):
		if file.ends_with(".json"):
			fixture_files.append(file)
	fixture_files.sort()
	var c1_before_p: int = int(stats["packed"])
	var c1_before_f: int = int(stats["fights"])
	var f_idx: int = 0
	for file in fixture_files:
		var fname: String = str(file).trim_suffix(".json")
		var loaded: Dictionary = _load_fixture_profiles(fname)
		if not bool(loaded["ok"]):
			stats["compile_errors"] = int(stats["compile_errors"]) + 1
			if (stats["errors"] as Array).size() < 20:
				(stats["errors"] as Array).append("fixture %s: %s" % [fname, str(loaded["error"])])
			continue
		_soak_pack_and_fight("fixture:" + fname, loaded["a"] as FighterProfile, loaded["b"] as FighterProfile,
			_seed + f_idx, stats)
		f_idx += 1
	_log("[soak:fixtures] %d fixtures -> packed=%d  fights=%d  refusals=%d  errors=%d" % [
		fixture_files.size(), int(stats["packed"]) - c1_before_p, int(stats["fights"]) - c1_before_f,
		int(stats["refusals"]), int(stats["fight_errors"]) + int(stats["compile_errors"])])

	# Corpus 2: Full compiled real NPC cohort (every NPC packed & fought in a same-realm bout).
	var c2_before_p: int = int(stats["packed"])
	var c2_before_f: int = int(stats["fights"])
	var c2_before_r: int = int(stats["refusals"])
	var c2_before_e: int = int(stats["fight_errors"])
	var n_npc: int = _npc_profiles.size()
	for r in 5:
		var pool: Array = _npc_by_realm.get(r, []) as Array
		if pool.is_empty():
			continue
		var i: int = 0
		while i < pool.size():
			var ia: int = int(pool[i])
			var ib: int = int(pool[i + 1]) if (i + 1 < pool.size()) else int(pool[0])
			var label: String = "npc:R%d:%s_vs_%s" % [r, _npc_ids[ia], _npc_ids[ib]]
			_soak_pack_and_fight(label, _npc_profiles[ia], _npc_profiles[ib], _seed + 10000 + r * 1000 + i, stats)
			i += 2
	_log("[soak:npcs]     %d NPCs -> packed=%d  fights=%d  refusals=%d  fight_errors=%d" % [
		n_npc, int(stats["packed"]) - c2_before_p, int(stats["fights"]) - c2_before_f,
		int(stats["refusals"]) - c2_before_r, int(stats["fight_errors"]) - c2_before_e])

	# Corpus 3: All library builds (compile_cases.json covering every named item & library art,
	# plus combat_reference_fighters.json and every RatingLadder rung).
	var c3_before_p: int = int(stats["packed"])
	var c3_before_f: int = int(stats["fights"])
	var c3_before_r: int = int(stats["refusals"])
	var c3_before_e: int = int(stats["fight_errors"]) + int(stats["compile_errors"])

	if not FileAccess.file_exists(COMPILE_CASES_PATH):
		stats["compile_errors"] = int(stats["compile_errors"]) + 1
		(stats["errors"] as Array).append("missing %s" % COMPILE_CASES_PATH)
	else:
		var parsed_cases: Variant = JSON.parse_string(FileAccess.get_file_as_string(COMPILE_CASES_PATH))
		if not (parsed_cases is Dictionary) or not ((parsed_cases as Dictionary).get("cases") is Array):
			stats["compile_errors"] = int(stats["compile_errors"]) + 1
			(stats["errors"] as Array).append("malformed %s" % COMPILE_CASES_PATH)
		else:
			var bfc := BuildFileCompiler.new(_gd)
			var loader := FighterProfileLoader.new(_k)
			var cases: Array = (parsed_cases as Dictionary)["cases"] as Array
			for ci in cases.size():
				var entry: Dictionary = cases[ci] as Dictionary
				var cname: String = str(entry.get("name", "case_%d" % ci))
				bfc.errors = []
				var rec: Dictionary = bfc.compile(entry.get("input", {}) as Dictionary)
				if rec.is_empty() or not bfc.errors.is_empty():
					stats["compile_errors"] = int(stats["compile_errors"]) + 1
					if (stats["errors"] as Array).size() < 20:
						(stats["errors"] as Array).append("library:%s compile error: %s" % [cname, "; ".join(bfc.errors)])
					continue
				loader.errors = []
				var prof: FighterProfile = loader.from_sim_build(rec, cname)
				if prof == null or not loader.errors.is_empty():
					stats["compile_errors"] = int(stats["compile_errors"]) + 1
					if (stats["errors"] as Array).size() < 20:
						(stats["errors"] as Array).append("library:%s load error: %s" % [cname, "; ".join(loader.errors)])
					continue
				_soak_pack_and_fight("library:" + cname, prof, prof, _seed + 20000 + ci, stats)

	# Reference fighters (typical, top_end, top_end_the_tu across realms 0..4).
	var ref_data: Dictionary = _gd.file(FighterCompiler.REFERENCE_FILE)
	var ref_fighters: Dictionary = ref_data.get("fighters", {}) as Dictionary
	var ref_idx: int = 0
	for kind in ref_fighters.keys():
		var rows: Array = ref_fighters[kind] as Array
		for r in rows.size():
			var r_errs: Array = []
			var r_prof: FighterProfile = FighterCompiler.from_data(str(kind), r, _gd, r_errs)
			if r_prof == null or not r_errs.is_empty():
				stats["compile_errors"] = int(stats["compile_errors"]) + 1
				if (stats["errors"] as Array).size() < 20:
					(stats["errors"] as Array).append("ref:%s_r%d: %s" % [str(kind), r, "; ".join(r_errs)])
				continue
			_soak_pack_and_fight("ref:%s_r%d" % [str(kind), r], r_prof, r_prof, _seed + 30000 + ref_idx, stats)
			ref_idx += 1

	# RatingLadder rungs across realms 0..4.
	var ladder := RatingLadder.from_game_data(_gd)
	var rung_idx: int = 0
	if not ladder.errors.is_empty():
		stats["compile_errors"] = int(stats["compile_errors"]) + 1
		if (stats["errors"] as Array).size() < 20:
			(stats["errors"] as Array).append("ladder load: %s" % "; ".join(ladder.errors))
	else:
		for r in 5:
			for k_rung in range(-ladder.k_max, ladder.k_max + 1):
				var rp: FighterProfile = ladder.rung_profile(r, k_rung)
				if rp == null:
					stats["compile_errors"] = int(stats["compile_errors"]) + 1
					if (stats["errors"] as Array).size() < 20:
						(stats["errors"] as Array).append("ladder:R%d@%d returned null" % [r, k_rung])
					continue
				_soak_pack_and_fight("ladder:R%d@%d" % [r, k_rung], rp, rp, _seed + 40000 + rung_idx, stats)
				rung_idx += 1

	_log("[soak:library]  compile_cases + ref + ladder -> packed=%d  fights=%d  refusals=%d  errors=%d" % [
		int(stats["packed"]) - c3_before_p, int(stats["fights"]) - c3_before_f,
		int(stats["refusals"]) - c3_before_r,
		(int(stats["fight_errors"]) + int(stats["compile_errors"])) - c3_before_e])

	for err_line in (stats["errors"] as Array):
		_log("  ERROR: %s" % str(err_line))

	var total_bad: int = int(stats["refusals"]) + int(stats["fight_errors"]) + int(stats["compile_errors"])
	if total_bad == 0 and int(stats["packed"]) > 0 and int(stats["fights"]) > 0:
		_record("soak", "PASS", "packed=%d profiles (0 refusals), ran=%d fights (0 errors)" % [
			int(stats["packed"]), int(stats["fights"])])
	else:
		_record("soak", "FAIL", "packed=%d refusals=%d fights=%d fight_errors=%d compile_errors=%d" % [
			int(stats["packed"]), int(stats["refusals"]), int(stats["fights"]),
			int(stats["fight_errors"]), int(stats["compile_errors"])])
