extends SceneTree
## Reusable Slice 0–5 verification gate for the native C++ fight core (ADR-0015).
##
## Evolved from `prototypes/native-fight-spike/harness/spike.gd` and `tests/parity/combat_parity_test.gd`.
## Reaches the GDExtension exclusively via `ClassDB` and dynamically loaded adapter scripts under
## `res://src/gameplay/combat/fight/native/` so missing DLLs or unrefreshed class caches never cause parse errors.
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/perf/native_slice_gate.gd -- \
##       --slice=1 --mode=all [--paired-seeds=100] [--chancy-seeds=1000] [--fixture=<name>]
##
## Modes:
##   rng      - Verify FightCore registration, is_debug_build(), and 16,000 PCG32 draws across 8 seeds (0 diffs).
##   parity   - Run exact fixtures in the slice on native (FIXED, log on), unpack via NativeFightUnpack, and compare
##              every log row, winner, ending, time, and end state against tests/parity/expected/*.json (<= 1e-6).
##   paired   - Run all slice fixtures (exact + chancy) for N seeds in COIN mode on both GDScript Fight and native
##              FightCore, comparing winner/ending/time/layer/end-state/meters within 1e-6 (0 differing fights).
##   chancy   - Run chancy fixtures in the slice for N seeds in COIN mode on native and compare mean fight time
##              (<= 5%) and win shares (<= 0.05) against tests/parity/expected/*.json.
##   fallback - Verify FightBackend automatic fallback and forced-native error when the native DLL is absent.
##   all      - Run Slice 0 probe + rng + (for slice >= 1) parity + paired + chancy.

const BACKEND_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/fight_backend.gd"
const PACK_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/native_pack.gd"
const UNPACK_SCRIPT_PATH := "res://src/gameplay/combat/fight/native/native_unpack.gd"
const EXPECTED_DIR := "res://tests/parity/expected/"

const TOL := 1e-6
const TIME_TOL := 0.05
const SHARE_TOL := 0.05
const RNG_DRAWS_PER_SEED := 2000
const RNG_SEEDS: Array[int] = [0, 1, 3, 42, 12345, -7, 9007199254740993, 1 << 40]
const VALID_MODES: PackedStringArray = ["rng", "parity", "paired", "chancy", "fallback", "all"]
const WIN_KEYS: PackedStringArray = ["A", "B", "draw", "time", "flight"]

## Per-slice exact fixtures (cumulative across slices 1..5 = 49 exact fixtures).
const SLICE_1_EXACT: PackedStringArray = [
	"t1_hazards", "t1_mirror_qr", "t1_realm_gap", "t1_stall",
	"t2_wards_exact", "t2_shield_cycles",
	"t3_stacks_exact", "t3_statuses_exact", "t3_soul_exact",
]
const SLICE_2_EXACT: PackedStringArray = [
	"t4_effects_exact_a", "t4_effects_exact_b", "t4_mechanics_exact", "t4_sealed_exact",
	"t8_stage_exact",
]
const SLICE_3_EXACT: PackedStringArray = [
	"t4b_library_exact", "t4b_mechanics_exact",
	"t9_tree_exact_a", "t9_tree_exact_b",
	"t35_darkness_erosion_exact",
]
const SLICE_4_EXACT: PackedStringArray = [
	"t5_steps_exact_1", "t5_steps_exact_2", "t7_fixes_exact",
]
const SLICE_5_EXACT: PackedStringArray = [
	"t10_depth_exact", "t11_statuses_exact", "t12_upkeep_exact", "t13_window_draw_exact",
	"t14_window_ends_exact", "t16_escape_bound_exact", "t17_readables_exact", "t18_pill_smoke_exact",
	"t19_light_tags_exact", "t20_readings_exact", "t21_vocab_exact", "t22_move_exact",
	"t23_movements_exact", "t24_meter_exact", "t25_stance_ward_exact", "t26_bang_tam_kit_exact",
	"t27_b01_exact", "t28_b02_exact", "t29_b03_exact", "t30_b04_exact",
	"t31_b05_exact", "t32_b06_exact", "t33_stage6_leftovers_exact", "t34_curse_reflect_exact",
	"t36_companions_parity_exact", "t36_talismans_exact", "t37_phu_bao_exact",
]

## Per-slice chancy fixtures (cumulative across slices 1..5 = 13 chancy fixtures; 49 + 13 = 62 total).
const SLICE_1_CHANCY: PackedStringArray = [
	"t2_crit_evade_mirror", "t2_crit_vs_wards", "t3_chancy_marks",
	"t6_typical_mirror_r0", "t6_typical_mirror_r1", "t6_typical_mirror_r2",
	"t6_typical_mirror_r3", "t6_typical_mirror_r4",
]
const SLICE_2_CHANCY: PackedStringArray = ["t4_effects_chancy"]
const SLICE_3_CHANCY: PackedStringArray = ["t4b_chancy"]
const SLICE_4_CHANCY: PackedStringArray = ["t5_chancy"]
const SLICE_5_CHANCY: PackedStringArray = ["t15_escape_chancy", "t38_talisman_cleanse_chancy"]

var _slice: int = 1
var _mode: String = "all"
var _paired_seeds: int = 100
var _chancy_seeds: int = 1000
var _fixture_filter: String = ""

var _backend_script: Script = null
var _pack_script: Script = null
var _unpack_script: Script = null

var _core: Object = null
var _k: CombatConstants = null
var _nk: Object = null
var _empty_setup: Dictionary = {}

## Collected summary rows: Array of { "section": String, "status": String, "detail": String }.
var _summary_rows: Array[Dictionary] = []
var _had_failure: bool = false


func _init() -> void:
	var parse_err: String = _parse_args(OS.get_cmdline_user_args())
	if parse_err != "":
		printerr("ERROR: %s" % parse_err)
		_print_usage()
		quit(1)
		return

	print("========================================================================")
	print("Native FightCore Slice Gate  |  slice=%d  mode=%s  paired=%d  chancy=%d%s" % [
		_slice, _mode, _paired_seeds, _chancy_seeds,
		"" if _fixture_filter == "" else "  fixture=%s" % _fixture_filter,
	])
	print("========================================================================")

	if not _load_adapter_scripts():
		_print_summary_table()
		quit(1)
		return

	_k = CombatConstants.load_file()
	if _k == null or not _k.errors.is_empty():
		var err_str: String = "null" if _k == null else "; ".join(_k.errors)
		_record("constants", "FAIL", "CombatConstants.load_file() failed: %s" % err_str)
		_print_summary_table()
		quit(1)
		return

	if _mode == "fallback":
		_run_fallback_mode()
		_print_summary_table()
		quit(1 if _had_failure else 0)
		return

	if not _init_native_core():
		_print_summary_table()
		quit(1)
		return

	var exact_list: PackedStringArray = _exact_fixtures_for_slice(_slice)
	var chancy_list: PackedStringArray = _chancy_fixtures_for_slice(_slice)
	if _fixture_filter != "":
		var filtered: Dictionary = _apply_fixture_filter(exact_list, chancy_list, _fixture_filter)
		if not bool(filtered["ok"]):
			_record("filter", "FAIL", str(filtered["error"]))
			_print_summary_table()
			quit(1)
			return
		exact_list = filtered["exact"] as PackedStringArray
		chancy_list = filtered["chancy"] as PackedStringArray

	if _mode == "rng" or _mode == "all":
		_run_rng_mode()

	if _mode == "parity" or _mode == "all":
		if _slice == 0:
			_record("parity", "SKIP", "slice 0 has 0 fixtures")
		elif exact_list.is_empty():
			if _fixture_filter != "" and _mode == "all":
				_record("parity", "SKIP", "fixture '%s' is chancy (0 exact fixtures)" % _fixture_filter)
			else:
				_record("parity", "FAIL", "no exact fixtures selected")
		else:
			_run_parity_mode(exact_list)

	if _mode == "paired" or _mode == "all":
		if _slice == 0:
			_record("paired", "SKIP", "slice 0 has 0 fixtures")
		else:
			var paired_list: PackedStringArray = PackedStringArray()
			paired_list.append_array(exact_list)
			paired_list.append_array(chancy_list)
			if paired_list.is_empty():
				_record("paired", "FAIL", "no fixtures selected")
			else:
				_run_paired_mode(paired_list)

	if _mode == "chancy" or _mode == "all":
		if _slice == 0:
			_record("chancy", "SKIP", "slice 0 has 0 fixtures")
		elif chancy_list.is_empty():
			if _fixture_filter != "" and _mode == "all":
				_record("chancy", "SKIP", "fixture '%s' is exact (0 chancy fixtures)" % _fixture_filter)
			else:
				_record("chancy", "FAIL", "no chancy fixtures selected")
		else:
			_run_chancy_mode(chancy_list)

	_print_summary_table()
	quit(1 if _had_failure else 0)


## Parses user CLI flags from [param args]. Returns an error string or "".
func _parse_args(args: PackedStringArray) -> String:
	for raw in args:
		var a: String = raw.strip_edges()
		if a == "" or a == "--":
			continue
		if a.begins_with("--slice="):
			var v: String = a.substr(8)
			if not v.is_valid_int():
				return "invalid --slice value: '%s' (expected 0..5)" % v
			_slice = int(v)
			if _slice < 0 or _slice > 5:
				return "--slice=%d out of range (expected 0..5)" % _slice
		elif a.begins_with("--mode="):
			_mode = a.substr(7).to_lower()
			if not VALID_MODES.has(_mode):
				return "invalid --mode value: '%s' (expected %s)" % [_mode, "|".join(VALID_MODES)]
		elif a.begins_with("--paired-seeds="):
			var v: String = a.substr(15)
			if not v.is_valid_int() or int(v) < 1:
				return "invalid --paired-seeds value: '%s' (expected >= 1)" % v
			_paired_seeds = int(v)
		elif a.begins_with("--chancy-seeds="):
			var v: String = a.substr(15)
			if not v.is_valid_int() or int(v) < 1:
				return "invalid --chancy-seeds value: '%s' (expected >= 1)" % v
			_chancy_seeds = int(v)
		elif a.begins_with("--fixture="):
			_fixture_filter = a.substr(10).strip_edges()
			if _fixture_filter.ends_with(".json"):
				_fixture_filter = _fixture_filter.substr(0, _fixture_filter.length() - 5)
		elif a.begins_with("--fight-backend="):
			# Allowed pass-through flag read by FightBackend.resolved() if needed.
			continue
		else:
			return "unknown argument: '%s'" % a
	return ""


func _print_usage() -> void:
	print("Usage: godot --headless --path . -s res://tools/perf/native_slice_gate.gd -- \\")
	print("       --slice=0..5 --mode=rng|parity|paired|chancy|fallback|all \\")
	print("       [--paired-seeds=100] [--chancy-seeds=1000] [--fixture=<name>]")


## Loads FightBackend, NativeFightPack, and NativeFightUnpack via load() so this harness runs
## without depending on `.godot/global_script_class_cache.cfg`.
func _load_adapter_scripts() -> bool:
	var loaded_backend: Variant = load(BACKEND_SCRIPT_PATH)
	var loaded_pack: Variant = load(PACK_SCRIPT_PATH)
	var loaded_unpack: Variant = load(UNPACK_SCRIPT_PATH)
	if not (loaded_backend is Script) or not (loaded_backend as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % BACKEND_SCRIPT_PATH)
		return false
	if not (loaded_pack is Script) or not (loaded_pack as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % PACK_SCRIPT_PATH)
		return false
	if not (loaded_unpack is Script) or not (loaded_unpack as Script).can_instantiate():
		_record("adapter", "FAIL", "failed to load %s" % UNPACK_SCRIPT_PATH)
		return false
	_backend_script = loaded_backend as Script
	_pack_script = loaded_pack as Script
	_unpack_script = loaded_unpack as Script
	return true


## Returns true if [param scr] defines a method (static or instance) named [param method_name].
static func _script_has_method(scr: Script, method_name: String) -> bool:
	if scr == null:
		return false
	for m in scr.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false


## Resolves a FightBackend.Kind enum value dynamically from the loaded script constant map.
func _backend_kind(key: String, default_val: int) -> int:
	if _backend_script != null:
		var cmap: Dictionary = _backend_script.get_script_constant_map()
		var kind_enum: Variant = cmap.get("Kind", null)
		if kind_enum is Dictionary and (kind_enum as Dictionary).has(key):
			return int((kind_enum as Dictionary)[key])
	return default_val


## Verifies Slice 0 registration (ClassDB + FightBackend.get_core() + is_debug_build()) and packs CombatConstants.
func _init_native_core() -> bool:
	var class_exists: bool = ClassDB.class_exists(&"FightCore")
	var probe_exists: bool = ClassDB.class_exists(&"FightProbe")
	var avail: bool = bool(_backend_script.call(&"is_native_available")) if _script_has_method(_backend_script, "is_native_available") else class_exists
	if not class_exists or not avail:
		_record("slice0", "FAIL", "FightCore not registered (ClassDB=%s, FightBackend.is_native_available=%s)" % [
			str(class_exists), str(avail)])
		return false

	var core_var: Variant = _backend_script.call(&"get_core")
	if not (core_var is Object) or core_var == null:
		_record("slice0", "FAIL", "FightBackend.get_core() returned null despite ClassDB.class_exists(&\"FightCore\")")
		return false
	_core = core_var as Object

	if not _core.has_method(&"is_debug_build"):
		_record("slice0", "FAIL", "FightCore is missing method is_debug_build()")
		return false
	var is_dbg: bool = bool(_core.call(&"is_debug_build"))
	print("[slice0] FightCore registered=true  is_debug_build=%s  FightProbe=%s" % [str(is_dbg), str(probe_exists)])
	_record("slice0", "PASS", "FightCore=true, is_debug_build=%s, FightProbe=%s" % [str(is_dbg), str(probe_exists)])

	if _script_has_method(_pack_script, "setup_to_dict"):
		var s_var: Variant = _pack_script.call(&"setup_to_dict", {})
		_empty_setup = s_var as Dictionary if s_var is Dictionary else {}
	else:
		_empty_setup = {}

	# Pack constants once (needed for parity/paired/chancy; also sanity-checked on slice 0).
	var nk_var: Variant = null
	if _script_has_method(_pack_script, "pack_constants_cached"):
		nk_var = _pack_script.call(&"pack_constants_cached", _core, _k)
	else:
		var kd_var: Variant = _pack_script.call(&"constants_to_dict", _k)
		if kd_var is Dictionary:
			nk_var = _core.call(&"pack_constants", kd_var)
	if not (nk_var is Object) or nk_var == null:
		_record("pack_k", "FAIL", "pack_constants returned null")
		return false
	_nk = nk_var as Object
	var nk_err: String = str(_nk.call(&"get_error"))
	if nk_err != "":
		_record("pack_k", "FAIL", "pack_constants error: %s" % nk_err)
		return false
	return true


## Returns cumulative exact fixture names up through [param slice_num] (0..5).
static func _exact_fixtures_for_slice(slice_num: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if slice_num >= 1:
		out.append_array(SLICE_1_EXACT)
	if slice_num >= 2:
		out.append_array(SLICE_2_EXACT)
	if slice_num >= 3:
		out.append_array(SLICE_3_EXACT)
	if slice_num >= 4:
		out.append_array(SLICE_4_EXACT)
	if slice_num >= 5:
		out.append_array(SLICE_5_EXACT)
	return out


## Returns cumulative chancy fixture names up through [param slice_num] (0..5).
static func _chancy_fixtures_for_slice(slice_num: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if slice_num >= 1:
		out.append_array(SLICE_1_CHANCY)
	if slice_num >= 2:
		out.append_array(SLICE_2_CHANCY)
	if slice_num >= 3:
		out.append_array(SLICE_3_CHANCY)
	if slice_num >= 4:
		out.append_array(SLICE_4_CHANCY)
	if slice_num >= 5:
		out.append_array(SLICE_5_CHANCY)
	return out


## Filters [param exact_list] and [param chancy_list] to a single fixture [param target].
static func _apply_fixture_filter(exact_list: PackedStringArray, chancy_list: PackedStringArray,
		target: String) -> Dictionary:
	var ex: PackedStringArray = PackedStringArray()
	var ch: PackedStringArray = PackedStringArray()
	if exact_list.has(target):
		ex.append(target)
	if chancy_list.has(target):
		ch.append(target)
	if ex.is_empty() and ch.is_empty():
		var found_in: int = -1
		for s in range(1, 6):
			if _exact_fixtures_for_slice(s).has(target) or _chancy_fixtures_for_slice(s).has(target):
				found_in = s
				break
		if found_in > 0:
			return {"ok": false, "error": "fixture '%s' belongs to slice %d (not in requested slice)" % [target, found_in]}
		return {"ok": false, "error": "unknown fixture '%s'" % target}
	return {"ok": true, "exact": ex, "chancy": ch}


## Reads an expected JSON document from `res://tests/parity/expected/<name>.json`.
func _read_expected(fixture_name: String) -> Dictionary:
	var path: String = EXPECTED_DIR + fixture_name + ".json"
	if not FileAccess.file_exists(path):
		return {"_error": "expected file missing: %s" % path}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {"_error": "invalid JSON in %s" % path}
	return parsed as Dictionary


## Loads GDScript FighterProfiles for a fixture without native packing.
## Returns {"ok": true, "a": FighterProfile, "b": FighterProfile} or {"ok": false, "error": String}.
func _load_gd_profiles(doc: Dictionary, fixture_name: String) -> Dictionary:
	if doc.has("_error"):
		return {"ok": false, "error": str(doc["_error"])}
	var loader := FighterProfileLoader.new(_k)
	var a_dict: Dictionary = doc.get("a", {}) as Dictionary
	var b_dict: Dictionary = doc.get("b", {}) as Dictionary
	var a: FighterProfile = loader.from_sim_build(a_dict, fixture_name + ".a")
	var b: FighterProfile = loader.from_sim_build(b_dict, fixture_name + ".b")
	if not loader.errors.is_empty():
		return {"ok": false, "error": "loader errors: %s" % "; ".join(loader.errors)}
	return {"ok": true, "a": a, "b": b}


## Packs one FighterProfile via NativeFightPack. Returns {"ok": true, "handle": Object} or {"ok": false, "error": String}.
func _pack_one_profile(p: FighterProfile) -> Dictionary:
	if _script_has_method(_pack_script, "pack_profile_cached"):
		var pr_var: Variant = _pack_script.call(&"pack_profile_cached", _core, _nk, _k, p)
		if pr_var is Dictionary:
			var pr: Dictionary = pr_var as Dictionary
			if bool(pr.get("ok", false)):
				var h: Variant = pr.get("handle", null)
				if h is Object and h != null:
					var herr: String = str((h as Object).call(&"get_error"))
					if herr != "":
						return {"ok": false, "error": "native handle error: %s" % herr}
					return {"ok": true, "handle": h as Object}
				return {"ok": false, "error": "pack_profile_cached returned ok=true with null handle"}
			return {"ok": false, "error": "pack refused: %s" % str(pr.get("reason", pr.get("error", "unknown")))}
		if pr_var is Object and pr_var != null:
			var herr2: String = str((pr_var as Object).call(&"get_error"))
			if herr2 != "":
				return {"ok": false, "error": "native pack error: %s" % herr2}
			return {"ok": true, "handle": pr_var as Object}
		return {"ok": false, "error": "pack_profile_cached returned unexpected null"}

	var pd_var: Variant = _pack_script.call(&"profile_to_dict", _k, p)
	if not (pd_var is Dictionary):
		return {"ok": false, "error": "profile_to_dict did not return Dictionary"}
	var pd: Dictionary = pd_var as Dictionary
	if pd.has("refused"):
		return {"ok": false, "error": "packer refused: %s" % str(pd["refused"])}
	var nh_var: Variant = _core.call(&"pack_profile", _nk, pd)
	if not (nh_var is Object) or nh_var == null:
		return {"ok": false, "error": "FightCore.pack_profile returned null"}
	var nh: Object = nh_var as Object
	var nerr: String = str(nh.call(&"get_error"))
	if nerr != "":
		return {"ok": false, "error": "FightCore.pack_profile error: %s" % nerr}
	return {"ok": true, "handle": nh}


## Loads both GDScript profiles and packed native handles for a fixture.
func _load_fixture_pair(doc: Dictionary, fixture_name: String) -> Dictionary:
	var gd: Dictionary = _load_gd_profiles(doc, fixture_name)
	if not bool(gd["ok"]):
		return gd
	var a: FighterProfile = gd["a"] as FighterProfile
	var b: FighterProfile = gd["b"] as FighterProfile
	var pa: Dictionary = _pack_one_profile(a)
	if not bool(pa["ok"]):
		return {"ok": false, "error": "side A %s" % str(pa["error"])}
	var pb: Dictionary = _pack_one_profile(b)
	if not bool(pb["ok"]):
		return {"ok": false, "error": "side B %s" % str(pb["error"])}
	return {
		"ok": true,
		"a": a,
		"b": b,
		"na": pa["handle"],
		"nb": pb["handle"],
	}


## Runs native FightCore.run() and unpacks the result via NativeFightUnpack.to_fight_result().
## Returns {"ok": true, "raw": Dictionary, "result": FightResult} or {"ok": false, "error": String}.
func _run_native_unpacked(na: Object, nb: Object, a: FighterProfile, b: FighterProfile,
		fight_seed: int, fixed_order: bool, log_enabled: bool) -> Dictionary:
	var raw_var: Variant = _core.call(&"run", na, nb, _nk, fight_seed, fixed_order, _empty_setup, log_enabled)
	if not (raw_var is Dictionary):
		return {"ok": false, "error": "FightCore.run() did not return Dictionary"}
	var raw: Dictionary = raw_var as Dictionary
	var run_err: String = str(raw.get("error", ""))
	if run_err != "":
		return {"ok": false, "error": "FightCore.run() error: %s" % run_err}
	var res_var: Variant = _unpack_script.call(&"to_fight_result", raw, a, b)
	if not (res_var is FightResult) or res_var == null:
		return {"ok": false, "error": "NativeFightUnpack.to_fight_result() returned null/non-FightResult"}
	var res: FightResult = res_var as FightResult
	if res.a_end == null or res.b_end == null:
		return {"ok": false, "error": "unpacked FightResult has null a_end or b_end"}
	return {"ok": true, "raw": raw, "result": res}


# ==============================================================================
# MODE: rng
# ==============================================================================

func _run_rng_mode() -> void:
	print("")
	print("--- [rng] Comparing FightCore.rng_probe vs RandomNumberGenerator (%d seeds x %d draws) ---" % [
		RNG_SEEDS.size(), RNG_DRAWS_PER_SEED])
	var total: int = 0
	var diffs: int = 0
	var first_diff: String = ""

	for seed_v in RNG_SEEDS:
		var g := RandomNumberGenerator.new()
		g.seed = seed_v
		var nat_var: Variant = _core.call(&"rng_probe", seed_v, RNG_DRAWS_PER_SEED)
		if not (nat_var is PackedFloat64Array):
			diffs += RNG_DRAWS_PER_SEED
			total += RNG_DRAWS_PER_SEED
			if first_diff == "":
				first_diff = "seed %d: rng_probe did not return PackedFloat64Array" % seed_v
			continue
		var nat: PackedFloat64Array = nat_var as PackedFloat64Array
		if nat.size() != RNG_DRAWS_PER_SEED:
			diffs += RNG_DRAWS_PER_SEED
			total += RNG_DRAWS_PER_SEED
			if first_diff == "":
				first_diff = "seed %d: rng_probe returned %d draws, expected %d" % [
					seed_v, nat.size(), RNG_DRAWS_PER_SEED]
			continue
		for i in RNG_DRAWS_PER_SEED:
			total += 1
			var gd_val: float = g.randf()
			var nat_val: float = nat[i]
			if gd_val != nat_val:
				diffs += 1
				if first_diff == "":
					first_diff = "seed %d draw %d: gd=%.17g native=%.17g" % [seed_v, i, gd_val, nat_val]

	if diffs == 0:
		print("PASS rng: %d draws compared across %d seeds, 0 differ" % [total, RNG_SEEDS.size()])
		_record("rng", "PASS", "%d/%d draws identical (0 diffs)" % [total, total])
	else:
		print("FAIL rng: %d/%d draws differ (%s)" % [diffs, total, first_diff])
		_record("rng", "FAIL", "%d/%d differ; first: %s" % [diffs, total, first_diff])


# ==============================================================================
# MODE: parity
# ==============================================================================

## Compares a FightResult against an expected JSON document (matching combat_parity_test.gd _compare()).
## Returns {"diff": String, "max_diff": float}.
static func _compare_result_to_expected(doc: Dictionary, r: FightResult) -> Dictionary:
	var mx: float = 0.0
	var rows: Array = doc.get("rows", []) as Array
	var n: int = mini(rows.size(), r.log_rows.size())
	for i in n:
		var got: Array = r.log_rows[i].to_array()
		var want: Array = rows[i] as Array
		if got.size() != want.size():
			return {"diff": "row %d length %d, sim %d: %s vs %s" % [i, got.size(), want.size(), str(got), str(want)], "max_diff": mx}
		for j in want.size():
			var w: Variant = want[j]
			var g: Variant = got[j]
			if w is String:
				if str(g) != w:
					return {"diff": "row %d field %d is %s, sim %s: %s vs %s" % [i, j, str(g), w, str(got), str(want)], "max_diff": mx}
			else:
				var dlt: float = absf(float(g) - float(w))
				mx = maxf(mx, dlt)
				if dlt > TOL:
					return {"diff": "row %d field %d is %.9f, sim %.9f (diff %s): %s vs %s" % [
						i, j, float(g), float(w), String.num_scientific(dlt), str(got), str(want)], "max_diff": mx}
	if r.log_rows.size() != rows.size():
		return {"diff": "%d rows, sim %d" % [r.log_rows.size(), rows.size()], "max_diff": mx}

	var res: Dictionary = doc.get("result", {}) as Dictionary
	if r.t_ms != int(res.get("t_ms", -1)):
		return {"diff": "ended at %d ms, sim %d" % [r.t_ms, int(res.get("t_ms", -1))], "max_diff": mx}
	var sec_diff: float = absf(r.seconds - float(r.t_ms) / 1000.0)
	if sec_diff > 1e-9:
		return {"diff": "seconds %.9f inconsistent with t_ms %d" % [r.seconds, r.t_ms], "max_diff": mx}

	var want_win: String = str(res.get("win", ""))
	if r.win_code() != want_win:
		return {"diff": "win %s, sim %s" % [r.win_code(), want_win], "max_diff": mx}
	var ending_err: String = _check_ending_consistency(r, want_win)
	if ending_err != "":
		return {"diff": ending_err, "max_diff": mx}

	for side_idx in 2:
		var side_key: String = "A" if side_idx == 0 else "B"
		var want_s: Dictionary = res.get(side_key, {}) as Dictionary
		var e: FighterEnd = r.a_end if side_idx == 0 else r.b_end
		var pairs: Array = [
			["hp", e.health],
			["qi", e.linh_luc],
			["hp_max", e.health_max],
			["qi_base", e.linh_luc_base],
			["dealt", e.dealt],
			["spent", e.spent],
			["fat", e.fatigue],
			["healed", e.healed],
			["ward_paid", e.ward_paid],
		]
		for pair in pairs:
			var kname: String = str(pair[0])
			var got_v: float = float(pair[1])
			var want_v: float = float(want_s.get(kname, 0.0))
			var dlt2: float = absf(got_v - want_v)
			mx = maxf(mx, dlt2)
			if dlt2 > TOL:
				return {"diff": "%s %s is %.9f, sim %.9f" % [side_key, kname, got_v, want_v], "max_diff": mx}
		var want_fired_raw: Array = want_s.get("fired", []) as Array
		var want_fired: Array = []
		for x in want_fired_raw:
			want_fired.append(int(x))
		if Array(e.fired) != want_fired:
			return {"diff": "%s fired %s, sim %s" % [side_key, str(Array(e.fired)), str(want_fired)], "max_diff": mx}
		if e.down != bool(want_s.get("down", false)):
			return {"diff": "%s down %s, sim %s" % [side_key, str(e.down), str(bool(want_s.get("down", false)))], "max_diff": mx}

	var tal_cmp: Dictionary = _compare_talisman_fields(
		r.talisman_usages, res.get("talisman_usages", null),
		r.phu_bao_charges_used, res.get("phu_bao_charges_used", null),
		r.blood_essence_hp_paid, res.get("blood_essence_hp_paid", null),
		r.talisman_non_fire_reasons, res.get("talisman_non_fire_reasons", null),
		"native", "sim", mx
	)
	if str(tal_cmp["diff"]) != "":
		return tal_cmp
	mx = float(tal_cmp["max_diff"])

	return {"diff": "", "max_diff": mx}


## Normalizes an Array or PackedStringArray into a plain Array of Strings for comparison.
static func _string_array(v: Variant) -> Array:
	var out: Array = []
	if v is PackedStringArray:
		for item in (v as PackedStringArray):
			out.append(str(item))
	elif v is Array:
		for item in (v as Array):
			out.append(str(item))
	return out


## Compares one side's talisman_usages Array of Dictionaries. Returns "" or first diff string.
static func _compare_talisman_usage_lists(got_v: Variant, want_v: Variant, side_key: String,
		label_got: String, label_want: String) -> String:
	var g_arr: Array = got_v as Array if got_v is Array else []
	var w_arr: Array = want_v as Array if want_v is Array else []
	if g_arr.size() != w_arr.size():
		return "talisman_usages.%s count %s=%d %s=%d" % [
			side_key, label_got, g_arr.size(), label_want, w_arr.size()]
	for i in w_arr.size():
		if not (g_arr[i] is Dictionary) or not (w_arr[i] is Dictionary):
			return "talisman_usages.%s[%d] non-Dictionary entry" % [side_key, i]
		var ge: Dictionary = g_arr[i] as Dictionary
		var we: Dictionary = w_arr[i] as Dictionary
		if ge.size() != we.size():
			return "talisman_usages.%s[%d] keys %s=%s %s=%s" % [
				side_key, i, label_got, str(ge.keys()), label_want, str(we.keys())]
		for k in we:
			if not ge.has(k):
				return "talisman_usages.%s[%d] missing key '%s' in %s" % [side_key, i, str(k), label_got]
			var ks: String = str(k)
			var gv: Variant = ge[k]
			var wv: Variant = we[k]
			if ks in ["slot", "tier", "fired", "stock_start", "stock_left"]:
				if int(gv) != int(wv):
					return "talisman_usages.%s[%d].%s %s=%d %s=%d" % [
						side_key, i, ks, label_got, int(gv), label_want, int(wv)]
			elif ks == "free_slot":
				if bool(gv) != bool(wv):
					return "talisman_usages.%s[%d].%s %s=%s %s=%s" % [
						side_key, i, ks, label_got, str(bool(gv)), label_want, str(bool(wv))]
			elif str(gv) != str(wv):
				return "talisman_usages.%s[%d].%s %s=%s %s=%s" % [
					side_key, i, ks, label_got, str(gv), label_want, str(wv)]
	return ""


## Compares FightResult talisman/Phu Bao tracking dictionaries per side ("A", "B").
## Any want_* argument set to null skips that field (used when expected JSON omits it).
static func _compare_talisman_fields(got_tu: Variant, want_tu: Variant,
		got_pb: Variant, want_pb: Variant,
		got_be: Variant, want_be: Variant,
		got_rs: Variant, want_rs: Variant,
		label_got: String, label_want: String, mx: float) -> Dictionary:
	for side_idx in 2:
		var side_key: String = "A" if side_idx == 0 else "B"
		if want_tu is Dictionary:
			var g_tu: Dictionary = got_tu as Dictionary if got_tu is Dictionary else {}
			var tu_err: String = _compare_talisman_usage_lists(
				g_tu.get(side_key, []), (want_tu as Dictionary).get(side_key, []),
				side_key, label_got, label_want)
			if tu_err != "":
				return {"diff": tu_err, "max_diff": mx}
		if want_pb is Dictionary:
			var g_pb_dict: Dictionary = got_pb as Dictionary if got_pb is Dictionary else {}
			var g_pb: int = int(g_pb_dict.get(side_key, 0))
			var w_pb: int = int((want_pb as Dictionary).get(side_key, 0))
			if g_pb != w_pb:
				return {"diff": "phu_bao_charges_used.%s %s=%d %s=%d" % [
					side_key, label_got, g_pb, label_want, w_pb], "max_diff": mx}
		if want_be is Dictionary:
			var g_be_dict: Dictionary = got_be as Dictionary if got_be is Dictionary else {}
			var g_be: float = float(g_be_dict.get(side_key, 0.0))
			var w_be: float = float((want_be as Dictionary).get(side_key, 0.0))
			var be_d: float = absf(g_be - w_be)
			mx = maxf(mx, be_d)
			if be_d > TOL:
				return {"diff": "blood_essence_hp_paid.%s %s=%.9f %s=%.9f (diff %s)" % [
					side_key, label_got, g_be, label_want, w_be, String.num_scientific(be_d)], "max_diff": mx}
		if want_rs is Dictionary:
			var g_rs_dict: Dictionary = got_rs as Dictionary if got_rs is Dictionary else {}
			var g_rs: Array = _string_array(g_rs_dict.get(side_key, []))
			var w_rs: Array = _string_array((want_rs as Dictionary).get(side_key, []))
			if g_rs != w_rs:
				return {"diff": "talisman_non_fire_reasons.%s %s=%s %s=%s" % [
					side_key, label_got, str(g_rs), label_want, str(w_rs)], "max_diff": mx}
	return {"diff": "", "max_diff": mx}


## Checks that winner, ending, and timed_out on [param r] are mutually consistent with [param win_code].
static func _check_ending_consistency(r: FightResult, win_code: String) -> String:
	match win_code:
		"A":
			if r.winner != FightResult.Winner.A or r.ending != FightResult.Ending.KNOCKOUT or r.timed_out:
				return "inconsistent result for A win (winner=%d ending=%d timed_out=%s)" % [
					r.winner, r.ending, str(r.timed_out)]
		"B":
			if r.winner != FightResult.Winner.B or r.ending != FightResult.Ending.KNOCKOUT or r.timed_out:
				return "inconsistent result for B win (winner=%d ending=%d timed_out=%s)" % [
					r.winner, r.ending, str(r.timed_out)]
		"draw":
			if r.winner != FightResult.Winner.DRAW or r.ending != FightResult.Ending.DRAW or r.timed_out:
				return "inconsistent result for draw (winner=%d ending=%d timed_out=%s)" % [
					r.winner, r.ending, str(r.timed_out)]
		"time":
			if r.winner != FightResult.Winner.DRAW or r.ending != FightResult.Ending.DRAW or not r.timed_out:
				return "inconsistent result for time (winner=%d ending=%d timed_out=%s)" % [
					r.winner, r.ending, str(r.timed_out)]
		"flight":
			if r.winner != FightResult.Winner.DRAW or r.ending != FightResult.Ending.FLIGHT or r.timed_out:
				return "inconsistent result for flight (winner=%d ending=%d timed_out=%s)" % [
					r.winner, r.ending, str(r.timed_out)]
	return ""


func _run_parity_mode(fixtures: PackedStringArray) -> void:
	print("")
	print("--- [parity] Exact fixtures (%d) native vs expected JSON (FIXED order, log on, tol=%s) ---" % [
		fixtures.size(), String.num_scientific(TOL)])
	var passed: int = 0
	var worst_diff: float = 0.0

	for fname in fixtures:
		var doc: Dictionary = _read_expected(fname)
		var loaded: Dictionary = _load_fixture_pair(doc, fname)
		if not bool(loaded["ok"]):
			print("FAIL %-30s  %s" % [fname, str(loaded["error"])])
			continue
		var a: FighterProfile = loaded["a"] as FighterProfile
		var b: FighterProfile = loaded["b"] as FighterProfile
		var na: Object = loaded["na"] as Object
		var nb: Object = loaded["nb"] as Object

		var run_res: Dictionary = _run_native_unpacked(na, nb, a, b, int(doc.get("seed", 0)), true, true)
		if not bool(run_res["ok"]):
			print("FAIL %-30s  %s" % [fname, str(run_res["error"])])
			continue
		var raw: Dictionary = run_res["raw"] as Dictionary
		var unpacked: FightResult = run_res["result"] as FightResult

		var raw_log: Array = raw.get("log", []) as Array
		if raw_log.size() != unpacked.log_rows.size():
			print("FAIL %-30s  unpack log count mismatch: raw=%d unpacked=%d" % [
				fname, raw_log.size(), unpacked.log_rows.size()])
			continue

		var cmp: Dictionary = _compare_result_to_expected(doc, unpacked)
		var d_str: String = str(cmp["diff"])
		var mx: float = float(cmp["max_diff"])
		worst_diff = maxf(worst_diff, mx)
		if d_str == "":
			passed += 1
			print("PASS %-30s  rows=%-4d  t=%-6d ms  win=%-6s  max_diff=%s" % [
				fname, unpacked.log_rows.size(), unpacked.t_ms, unpacked.win_code(), String.num_scientific(mx)])
		else:
			print("FAIL %-30s  max_diff=%s  %s" % [fname, String.num_scientific(mx), d_str.left(320)])

	if passed == fixtures.size():
		_record("parity", "PASS", "%d/%d exact PASS (max_diff=%s)" % [
			passed, fixtures.size(), String.num_scientific(worst_diff)])
	else:
		_record("parity", "FAIL", "%d/%d exact PASS (%d failed, max_diff=%s)" % [
			passed, fixtures.size(), fixtures.size() - passed, String.num_scientific(worst_diff)])


# ==============================================================================
# MODE: paired
# ==============================================================================

## Compares two FightResults (native unpacked vs GDScript oracle) on every tracked field within TOL.
## Returns {"diff": String, "max_diff": float}.
static func _compare_paired_results(nr: FightResult, gr: FightResult) -> Dictionary:
	var mx: float = 0.0
	if nr.winner != gr.winner:
		return {"diff": "winner native=%d gd=%d (win_code native=%s gd=%s)" % [
			nr.winner, gr.winner, nr.win_code(), gr.win_code()], "max_diff": mx}
	if nr.ending != gr.ending:
		return {"diff": "ending native=%d gd=%d" % [nr.ending, gr.ending], "max_diff": mx}
	if nr.timed_out != gr.timed_out:
		return {"diff": "timed_out native=%s gd=%s" % [str(nr.timed_out), str(gr.timed_out)], "max_diff": mx}
	if nr.fled_side != gr.fled_side:
		return {"diff": "fled_side native=%s gd=%s" % [nr.fled_side, gr.fled_side], "max_diff": mx}
	if nr.t_ms != gr.t_ms:
		return {"diff": "t_ms native=%d gd=%d" % [nr.t_ms, gr.t_ms], "max_diff": mx}
	if nr.deciding_layer != gr.deciding_layer:
		return {"diff": "deciding_layer native=%d gd=%d" % [nr.deciding_layer, gr.deciding_layer], "max_diff": mx}

	for side_idx in 2:
		var side_key: String = "a_end" if side_idx == 0 else "b_end"
		var ne: FighterEnd = nr.a_end if side_idx == 0 else nr.b_end
		var ge: FighterEnd = gr.a_end if side_idx == 0 else gr.b_end
		var float_pairs: Array = [
			["hp", ne.health, ge.health],
			["hp_max", ne.health_max, ge.health_max],
			["qi", ne.linh_luc, ge.linh_luc],
			["qi_base", ne.linh_luc_base, ge.linh_luc_base],
			["dealt", ne.dealt, ge.dealt],
			["spent", ne.spent, ge.spent],
			["fat", ne.fatigue, ge.fatigue],
			["healed", ne.healed, ge.healed],
			["ward_paid", ne.ward_paid, ge.ward_paid],
		]
		for fp in float_pairs:
			var dd: float = absf(float(fp[1]) - float(fp[2]))
			mx = maxf(mx, dd)
			if dd > TOL:
				return {"diff": "%s.%s native=%.9f gd=%.9f (diff %s)" % [
					side_key, str(fp[0]), float(fp[1]), float(fp[2]), String.num_scientific(dd)], "max_diff": mx}
		if Array(ne.fired) != Array(ge.fired):
			return {"diff": "%s.fired native=%s gd=%s" % [
				side_key, str(Array(ne.fired)), str(Array(ge.fired))], "max_diff": mx}
		if ne.down != ge.down:
			return {"diff": "%s.down native=%s gd=%s" % [side_key, str(ne.down), str(ge.down)], "max_diff": mx}
		if ne.crossed != ge.crossed:
			return {"diff": "%s.crossed native=%s gd=%s" % [side_key, str(ne.crossed), str(ge.crossed)], "max_diff": mx}
		if ne.wound != ge.wound:
			return {"diff": "%s.wound native=%d gd=%d" % [side_key, ne.wound, ge.wound], "max_diff": mx}

		# Compare meters dictionaries (same keys, values within TOL).
		if ne.meters.size() != ge.meters.size():
			return {"diff": "%s.meters keys native=%s gd=%s" % [
				side_key, str(ne.meters.keys()), str(ge.meters.keys())], "max_diff": mx}
		for mk in ge.meters:
			if not ne.meters.has(mk):
				return {"diff": "%s.meters missing key '%s'" % [side_key, str(mk)], "max_diff": mx}
			var md: float = absf(float(ne.meters[mk]) - float(ge.meters[mk]))
			mx = maxf(mx, md)
			if md > TOL:
				return {"diff": "%s.meters[%s] native=%.9f gd=%.9f (diff %s)" % [
					side_key, str(mk), float(ne.meters[mk]), float(ge.meters[mk]), String.num_scientific(md)], "max_diff": mx}

	var tal_cmp: Dictionary = _compare_talisman_fields(
		nr.talisman_usages, gr.talisman_usages,
		nr.phu_bao_charges_used, gr.phu_bao_charges_used,
		nr.blood_essence_hp_paid, gr.blood_essence_hp_paid,
		nr.talisman_non_fire_reasons, gr.talisman_non_fire_reasons,
		"native", "gd", mx
	)
	if str(tal_cmp["diff"]) != "":
		return tal_cmp
	mx = float(tal_cmp["max_diff"])

	return {"diff": "", "max_diff": mx}


func _run_paired_mode(fixtures: PackedStringArray) -> void:
	print("")
	print("--- [paired] All slice fixtures (%d) x %d seeds (COIN order, log off, native vs GDScript) ---" % [
		fixtures.size(), _paired_seeds])
	var total_fights: int = 0
	var total_diff: int = 0
	var load_failures: int = 0
	var worst_diff: float = 0.0

	for fname in fixtures:
		var doc: Dictionary = _read_expected(fname)
		var loaded: Dictionary = _load_fixture_pair(doc, fname)
		if not bool(loaded["ok"]):
			load_failures += 1
			print("FAIL %-30s  %s" % [fname, str(loaded["error"])])
			continue
		var a: FighterProfile = loaded["a"] as FighterProfile
		var b: FighterProfile = loaded["b"] as FighterProfile
		var na: Object = loaded["na"] as Object
		var nb: Object = loaded["nb"] as Object

		var diff_fights: int = 0
		var diff_winners: int = 0
		var max_d: float = 0.0
		var first_mismatch: String = ""

		for s in _paired_seeds:
			total_fights += 1
			var gr: FightResult = Fight.new(a, b, _k, s, Fight.Order.COIN, false).run()
			var run_res: Dictionary = _run_native_unpacked(na, nb, a, b, s, false, false)
			if not bool(run_res["ok"]):
				diff_fights += 1
				if first_mismatch == "":
					first_mismatch = "seed %d: %s" % [s, str(run_res["error"])]
				continue
			var nr: FightResult = run_res["result"] as FightResult
			var cmp: Dictionary = _compare_paired_results(nr, gr)
			max_d = maxf(max_d, float(cmp["max_diff"]))
			var d_str: String = str(cmp["diff"])
			if nr.win_code() != gr.win_code():
				diff_winners += 1
			if d_str != "":
				diff_fights += 1
				if first_mismatch == "":
					first_mismatch = "seed %d: %s" % [s, d_str]

		worst_diff = maxf(worst_diff, max_d)
		total_diff += diff_fights
		if diff_fights == 0:
			print("PASS %-30s  seeds=%-4d  diffs=0     win_diffs=0     max_diff=%s" % [
				fname, _paired_seeds, String.num_scientific(max_d)])
		else:
			print("FAIL %-30s  seeds=%-4d  diffs=%-4d  win_diffs=%-4d  max_diff=%s  first: %s" % [
				fname, _paired_seeds, diff_fights, diff_winners, String.num_scientific(max_d), first_mismatch])

	if total_diff == 0 and load_failures == 0:
		_record("paired", "PASS", "%d/%d fights identical (0 diffs, max_diff=%s)" % [
			total_fights, total_fights, String.num_scientific(worst_diff)])
	else:
		_record("paired", "FAIL", "%d/%d differing fights, %d load/pack failures (max_diff=%s)" % [
			total_diff, total_fights, load_failures, String.num_scientific(worst_diff)])


# ==============================================================================
# MODE: chancy
# ==============================================================================

func _run_chancy_mode(fixtures: PackedStringArray) -> void:
	print("")
	print("--- [chancy] Chancy fixtures (%d) x %d seeds on native (COIN order, time<=5%%, share<=0.05) ---" % [
		fixtures.size(), _chancy_seeds])
	var passed: int = 0
	var worst_rel_t: float = 0.0
	var worst_share: float = 0.0

	for fname in fixtures:
		var doc: Dictionary = _read_expected(fname)
		var loaded: Dictionary = _load_fixture_pair(doc, fname)
		if not bool(loaded["ok"]):
			print("FAIL %-30s  %s" % [fname, str(loaded["error"])])
			continue
		var a: FighterProfile = loaded["a"] as FighterProfile
		var b: FighterProfile = loaded["b"] as FighterProfile
		var na: Object = loaded["na"] as Object
		var nb: Object = loaded["nb"] as Object

		var wins: Dictionary = {"A": 0, "B": 0, "draw": 0, "time": 0, "flight": 0}
		var total_t: float = 0.0
		var run_err: String = ""

		for s in _chancy_seeds:
			var run_res: Dictionary = _run_native_unpacked(na, nb, a, b, s, false, false)
			if not bool(run_res["ok"]):
				run_err = "seed %d: %s" % [s, str(run_res["error"])]
				break
			var nr: FightResult = run_res["result"] as FightResult
			var wc: String = nr.win_code()
			wins[wc] = int(wins.get(wc, 0)) + 1
			total_t += nr.seconds

		if run_err != "":
			print("FAIL %-30s  %s" % [fname, run_err])
			continue

		var want: Dictionary = doc.get("stats", {}) as Dictionary
		var want_share: Dictionary = want.get("share", {}) as Dictionary
		var want_mean_t: float = float(want.get("mean_t", 0.0))
		var mean_t: float = total_t / float(_chancy_seeds)
		var rel_t: float = absf(mean_t - want_mean_t) / want_mean_t if want_mean_t > 0.0 else absf(mean_t)
		worst_rel_t = maxf(worst_rel_t, rel_t)

		var max_share_d: float = 0.0
		var bad_key: String = ""
		for key in WIN_KEYS:
			var got_s: float = float(wins[key]) / float(_chancy_seeds)
			var want_s: float = float(want_share.get(key, 0.0))
			var sd: float = absf(got_s - want_s)
			if sd > max_share_d:
				max_share_d = sd
			if sd > SHARE_TOL and bad_key == "":
				bad_key = "%s=%.3f vs sim %.3f (diff %.3f)" % [key, got_s, want_s, sd]
		worst_share = maxf(worst_share, max_share_d)

		var ok: bool = rel_t <= TIME_TOL and bad_key == ""
		var status_str: String = "PASS" if ok else "FAIL"
		if ok:
			passed += 1
		var detail: String = "mean=%.2fs (sim %.2fs, %.1f%%)  A=%.3f B=%.3f draw=%.3f flight=%.3f  max_share_diff=%.3f" % [
			mean_t, want_mean_t, rel_t * 100.0,
			float(wins["A"]) / float(_chancy_seeds),
			float(wins["B"]) / float(_chancy_seeds),
			float(wins["draw"]) / float(_chancy_seeds),
			float(wins["flight"]) / float(_chancy_seeds),
			max_share_d,
		]
		if not ok and bad_key != "":
			detail += "  [%s]" % bad_key
		print("%s %-30s  %s" % [status_str, fname, detail])

	if passed == fixtures.size():
		_record("chancy", "PASS", "%d/%d chancy PASS (max_time=%.1f%%, max_share=%.3f)" % [
			passed, fixtures.size(), worst_rel_t * 100.0, worst_share])
	else:
		_record("chancy", "FAIL", "%d/%d chancy PASS (%d failed, max_time=%.1f%%, max_share=%.3f)" % [
			passed, fixtures.size(), fixtures.size() - passed, worst_rel_t * 100.0, worst_share])


# ==============================================================================
# MODE: fallback (missing-DLL verification)
# ==============================================================================

func _run_fallback_mode() -> void:
	print("")
	print("--- [fallback] Verifying FightBackend behavior when native FightCore is unavailable ---")

	var class_exists: bool = ClassDB.class_exists(&"FightCore")
	var avail: bool = bool(_backend_script.call(&"is_native_available")) if _script_has_method(_backend_script, "is_native_available") else class_exists
	var core_var: Variant = _backend_script.call(&"get_core")
	if class_exists or avail or core_var != null:
		print("FAIL fallback.absent: native FightCore is loaded (ClassDB=%s, avail=%s, core!=null=%s); remove DLL before running --mode=fallback" % [
			str(class_exists), str(avail), str(core_var != null)])
		_record("fallback.absent", "FAIL", "FightCore is present; missing-DLL fallback requires absent DLL")
		return
	print("PASS fallback.absent: FightCore not registered, is_native_available=false, get_core=null")
	_record("fallback.absent", "PASS", "FightCore absent, no parse errors")

	if _script_has_method(_backend_script, "reset_for_tests"):
		_backend_script.call(&"reset_for_tests")

	var sample_name: String = _fixture_filter if _fixture_filter != "" else "t1_hazards"
	var doc: Dictionary = _read_expected(sample_name)
	var gd: Dictionary = _load_gd_profiles(doc, sample_name)
	if not bool(gd["ok"]):
		_record("fallback.load", "FAIL", "failed to load %s: %s" % [sample_name, str(gd["error"])])
		return
	var a: FighterProfile = gd["a"] as FighterProfile
	var b: FighterProfile = gd["b"] as FighterProfile
	var sample_seed: int = int(doc.get("seed", 3))

	var kind_auto: int = _backend_kind("AUTO", 0)
	var kind_native: int = _backend_kind("NATIVE", 1)
	var kind_gdscript: int = _backend_kind("GDSCRIPT", 2)

	# 1. AUTO must fall back to GDScript and match expected parity output.
	var auto_var: Variant = _backend_script.call(&"run", a, b, _k, sample_seed, Fight.Order.FIXED, {}, true, kind_auto)
	if not (auto_var is FightResult) or auto_var == null:
		print("FAIL fallback.auto: FightBackend.run(..., AUTO) returned null")
		_record("fallback.auto", "FAIL", "AUTO fallback returned null")
	else:
		var auto_cmp: Dictionary = _compare_result_to_expected(doc, auto_var as FightResult)
		if str(auto_cmp["diff"]) == "":
			print("PASS fallback.auto: AUTO fell back to GDScript and matched %s (max_diff=%s)" % [
				sample_name, String.num_scientific(float(auto_cmp["max_diff"]))])
			_record("fallback.auto", "PASS", "AUTO matched %s via GDScript fallback" % sample_name)
		else:
			print("FAIL fallback.auto: %s" % str(auto_cmp["diff"]).left(320))
			_record("fallback.auto", "FAIL", str(auto_cmp["diff"]).left(160))

	# 2. GDSCRIPT explicit must succeed and match expected parity output.
	var gd_var: Variant = _backend_script.call(&"run", a, b, _k, sample_seed, Fight.Order.FIXED, {}, true, kind_gdscript)
	if not (gd_var is FightResult) or gd_var == null:
		print("FAIL fallback.gdscript: FightBackend.run(..., GDSCRIPT) returned null")
		_record("fallback.gdscript", "FAIL", "GDSCRIPT returned null")
	else:
		var gd_cmp: Dictionary = _compare_result_to_expected(doc, gd_var as FightResult)
		if str(gd_cmp["diff"]) == "":
			print("PASS fallback.gdscript: GDSCRIPT matched %s (max_diff=%s)" % [
				sample_name, String.num_scientific(float(gd_cmp["max_diff"]))])
			_record("fallback.gdscript", "PASS", "GDSCRIPT matched %s" % sample_name)
		else:
			print("FAIL fallback.gdscript: %s" % str(gd_cmp["diff"]).left(320))
			_record("fallback.gdscript", "FAIL", str(gd_cmp["diff"]).left(160))

	# 3. Forced NATIVE without DLL must error explicitly (return null, never silent fallback).
	var nat_var: Variant = _backend_script.call(&"run", a, b, _k, sample_seed, Fight.Order.FIXED, {}, false, kind_native)
	if nat_var != null:
		print("FAIL fallback.forced_native: expected null when native DLL is missing, got %s" % str(nat_var))
		_record("fallback.forced_native", "FAIL", "forced NATIVE silently returned a result instead of null")
	else:
		print("PASS fallback.forced_native: forced NATIVE returned null (explicit error, no silent fallback)")
		_record("fallback.forced_native", "PASS", "forced NATIVE errored cleanly with null")

	# 4. Override / resolved() round-trip check when available.
	if _script_has_method(_backend_script, "set_override") and _script_has_method(_backend_script, "resolved"):
		_backend_script.call(&"set_override", kind_auto)
		var r_auto: int = int(_backend_script.call(&"resolved"))
		_backend_script.call(&"set_override", kind_native)
		var r_nat: int = int(_backend_script.call(&"resolved"))
		if _script_has_method(_backend_script, "reset_for_tests"):
			_backend_script.call(&"reset_for_tests")
		if r_auto == kind_auto and r_nat == kind_native:
			print("PASS fallback.override: set_override/resolved/reset_for_tests verified")
			_record("fallback.override", "PASS", "override round-trip ok")
		else:
			print("FAIL fallback.override: got AUTO=%d (want %d), NATIVE=%d (want %d)" % [
				r_auto, kind_auto, r_nat, kind_native])
			_record("fallback.override", "FAIL", "override mismatch")


# ==============================================================================
# Reporting
# ==============================================================================

func _record(section: String, status: String, detail: String) -> void:
	_summary_rows.append({"section": section, "status": status, "detail": detail})
	if status == "FAIL":
		_had_failure = true


func _print_summary_table() -> void:
	print("")
	print("========================================================================")
	print("SUMMARY  (slice=%d, mode=%s)" % [_slice, _mode])
	print("------------------------------------------------------------------------")
	print("%-22s | %-6s | %s" % ["CHECK", "STATUS", "DETAILS"])
	print("------------------------------------------------------------------------")
	for row in _summary_rows:
		print("%-22s | %-6s | %s" % [str(row["section"]), str(row["status"]), str(row["detail"])])
	print("------------------------------------------------------------------------")
	print("OVERALL: %s" % ("FAIL" if _had_failure else "PASS"))
	print("========================================================================")
