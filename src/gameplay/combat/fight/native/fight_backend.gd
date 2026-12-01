class_name FightBackend
extends RefCounted
## Native-only combat backend selector for 1v1 resolution (ADR-0015 Stage 1 cutover).
##
## Resolves once per process in strict precedence order:
## 1. CLI user argument [code]--fight-backend=auto|native[/code]
## 2. Project setting [code]combat/fight_backend[/code]
## 3. [constant DEFAULT_KIND] ([constant Kind.AUTO])
##
## Both [constant Kind.AUTO] and [constant Kind.NATIVE] require the native [code]FightCore[/code] GDExtension;
## the legacy GDScript hot loop has been retired and there is no silent fallback when the DLL is missing.
##
## Never names [code]FightCore[/code], [code]NativeConstants[/code], or [code]NativeProfile[/code] as GDScript
## type identifiers: all native discovery and invocation go through [ClassDB] and [method Object.call], so a
## missing DLL never triggers a GDScript parse error.

enum Kind { AUTO, NATIVE }

## Project setting key checked after CLI user args (ADR-0015 Decision 7).
const SETTING_KEY := "combat/fight_backend"
## CLI user-arg prefix (passed after `--` to the main app and rating workers).
const CLI_ARG_PREFIX := "--fight-backend="
## Default backend (ADR-0015 Stage 1 cutover: native FightCore is the sole combat runtime).
const DEFAULT_KIND: Kind = Kind.AUTO

static var _resolved_cached: bool = false
static var _resolved_kind: Kind = DEFAULT_KIND
static var _override_kind: int = -1
static var _core: Object = null
static var _state_mutex: Mutex = Mutex.new()


## Returns the backend kind resolved once per process (or the active test override if set).
static func resolved() -> Kind:
	_state_mutex.lock()
	if _override_kind >= 0:
		var ov: Kind = _int_to_kind(_override_kind)
		_state_mutex.unlock()
		return ov
	if _resolved_cached:
		var cached: Kind = _resolved_kind
		_state_mutex.unlock()
		return cached
	_resolved_kind = _resolve_from_env()
	_resolved_cached = true
	var resolved_k: Kind = _resolved_kind
	_state_mutex.unlock()
	return resolved_k


## Resets cached backend resolution, cached [code]FightCore[/code] instance, and weak packing caches.
## Intended for unit/integration tests.
static func reset_for_tests() -> void:
	_state_mutex.lock()
	_resolved_cached = false
	_resolved_kind = DEFAULT_KIND
	_override_kind = -1
	_core = null
	_state_mutex.unlock()
	NativeFightPack.clear_caches()


## Overrides [method resolved] for tests. Pass a [enum Kind] value, or [code]-1[/code] to clear the override.
static func set_override(kind: int) -> void:
	_state_mutex.lock()
	if kind < 0:
		_override_kind = -1
	else:
		_override_kind = int(_int_to_kind(kind))
	_state_mutex.unlock()


## Returns true when the native [code]FightCore[/code] GDExtension class is registered in [ClassDB].
static func is_native_available() -> bool:
	return ClassDB.class_exists(&"FightCore")


## Lazily instantiates and caches the native [code]FightCore[/code] object via [ClassDB].
## Returns [code]null[/code] when the native extension is not loaded.
static func get_core() -> Object:
	_state_mutex.lock()
	if _core != null:
		var existing_core: Object = _core
		_state_mutex.unlock()
		return existing_core
	if not is_native_available():
		_state_mutex.unlock()
		return null
	_core = ClassDB.instantiate(&"FightCore")
	var instantiated: Object = _core
	_state_mutex.unlock()
	return instantiated


## Returns the canonical string name ([code]"auto"[/code] or [code]"native"[/code]) for [param kind].
static func kind_name(kind: Kind) -> String:
	match kind:
		Kind.AUTO:
			return "auto"
		_:
			return "native"


## Parses a backend name string into [enum Kind], or returns [code]-1[/code] if unrecognized or retired.
static func parse_kind(raw: String) -> int:
	match raw.strip_edges().to_lower():
		"auto":
			return int(Kind.AUTO)
		"native":
			return int(Kind.NATIVE)
		"gdscript":
			push_error("FightBackend: GDScript fight engine has been retired; only native FightCore is supported")
			return -1
		_:
			return -1


## Returns the concrete backend name ([code]"native"[/code]) for forwarding to rating worker processes (ADR-0015 Decision 8).
static func effective_name() -> String:
	return "native"


## Runs one 1v1 fight through the native [code]FightCore[/code] backend and returns a [FightResult].
## Accepts either [FighterProfile] or pre-packed [code]NativeProfile[/code] handles for [param a] and [param b].
## Logs an explicit error and returns [code]null[/code] if the GDExtension is unavailable or the native run fails.
static func run(a: RefCounted, b: RefCounted, k: CombatConstants, fight_seed: int,
		order: int = Fight.Order.COIN, setup: Dictionary = {}, log_enabled: bool = false,
		force_kind: int = -1) -> FightResult:
	if a == null or b == null or k == null:
		push_error("FightBackend.run: a, b, and k must be non-null")
		return null
	var _effective: Kind = _int_to_kind(force_kind) if force_kind >= 0 else resolved()
	if not is_native_available():
		push_error("FightBackend: FightCore GDExtension is not loaded; native combat runtime is required (run native/fight_core/build.sh debug or check bin/fight_core.gdextension)")
		return null
	var strict_res: Dictionary = run_native_strict(a, b, k, fight_seed, order, setup, log_enabled)
	if bool(strict_res.get("ok", false)):
		return strict_res["result"] as FightResult
	push_error("FightBackend: native fight failed (%s)" % str(strict_res.get("reason", "unknown")))
	return null


## Runs a fight strictly on the native backend, returning raw status and native dictionaries directly.
## Accepts either [FighterProfile] or pre-packed [code]NativeProfile[/code] handles for [param a] and [param b].
## Returns [code]{"ok": true, "result": FightResult, "raw": Dictionary}[/code] or
## [code]{"ok": false, "reason": String}[/code].
static func run_native_strict(a: RefCounted, b: RefCounted, k: CombatConstants, fight_seed: int,
		order: int = Fight.Order.COIN, setup: Dictionary = {}, log_enabled: bool = false) -> Dictionary:
	if a == null or b == null or k == null:
		return {"ok": false, "reason": "null profile or constants"}
	if not is_native_available():
		return {"ok": false, "reason": "FightCore GDExtension is not loaded"}
	var core: Object = get_core()
	if core == null:
		return {"ok": false, "reason": "ClassDB.instantiate(&\"FightCore\") returned null"}
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if nk == null:
		return {"ok": false, "reason": "pack_constants failed"}
	var handle_a: RefCounted = null
	if NativeFightPack.is_native_profile(a):
		var err_a: String = str((a as Object).call(&"get_error"))
		if err_a != "":
			return {"ok": false, "reason": "side A refused: %s" % err_a}
		handle_a = a
	elif a is FighterProfile:
		var pa: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, a as FighterProfile)
		if not bool(pa.get("ok", false)):
			return {"ok": false, "reason": "side A refused: %s" % str(pa.get("reason", "unknown"))}
		handle_a = pa["handle"] as RefCounted
	else:
		return {"ok": false, "reason": "side A must be FighterProfile or NativeProfile"}
	var handle_b: RefCounted = null
	if NativeFightPack.is_native_profile(b):
		var err_b: String = str((b as Object).call(&"get_error"))
		if err_b != "":
			return {"ok": false, "reason": "side B refused: %s" % err_b}
		handle_b = b
	elif b is FighterProfile:
		var pb: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, b as FighterProfile)
		if not bool(pb.get("ok", false)):
			return {"ok": false, "reason": "side B refused: %s" % str(pb.get("reason", "unknown"))}
		handle_b = pb["handle"] as RefCounted
	else:
		return {"ok": false, "reason": "side B must be FighterProfile or NativeProfile"}
	var norm_setup: Dictionary = NativeFightPack.setup_to_dict(setup)
	var fixed_order: bool = order == int(Fight.Order.FIXED)
	var raw_var: Variant = core.call(&"run", handle_a, handle_b, nk, fight_seed, fixed_order, norm_setup, log_enabled)
	if not (raw_var is Dictionary):
		return {"ok": false, "reason": "FightCore.run returned non-Dictionary"}
	var raw: Dictionary = raw_var as Dictionary
	if raw.has("error") and str(raw["error"]) != "":
		return {"ok": false, "reason": str(raw["error"])}
	var fp_a: FighterProfile = a as FighterProfile if a is FighterProfile else null
	var fp_b: FighterProfile = b as FighterProfile if b is FighterProfile else null
	var unpacked: FightResult = NativeFightUnpack.to_fight_result(raw, fp_a, fp_b)
	if unpacked == null:
		return {"ok": false, "reason": "NativeFightUnpack.to_fight_result failed"}
	return {"ok": true, "result": unpacked, "raw": raw}


## Returns a thread-safe cooperative cancellation token ([code]NativeBatchCancel[/code]) for native batch calls,
## or [code]null[/code] when the native extension is not loaded.
static func make_batch_cancel() -> RefCounted:
	if not ClassDB.class_exists(&"NativeBatchCancel"):
		return null
	return ClassDB.instantiate(&"NativeBatchCancel") as RefCounted


## Compiles a compact [param build_file] directly into an immutable [code]NativeProfile[/code] handle
## via [code]FightCore.compile_build_file[/code] without building an intermediate GDScript [FighterProfile].
## When [param errors] is an [Array], appends failure reasons into it instead of logging via [method push_error].
## Returns [code]null[/code] when the native extension is unavailable or compilation fails.
static func compile_build_file(gd: GameData, build_file: Dictionary, errors: Variant = null) -> RefCounted:
	if gd == null:
		var msg_gd := "FightBackend.compile_build_file: gd must be non-null"
		if errors is Array:
			(errors as Array).append(msg_gd)
		else:
			push_error(msg_gd)
		return null
	if not is_native_available():
		var msg_av := "FightBackend.compile_build_file: FightCore GDExtension is not loaded"
		if errors is Array:
			(errors as Array).append(msg_av)
		else:
			push_error(msg_av)
		return null
	var core: Object = get_core()
	if core == null:
		var msg_co := "FightBackend.compile_build_file: ClassDB.instantiate(&\"FightCore\") returned null"
		if errors is Array:
			(errors as Array).append(msg_co)
		else:
			push_error(msg_co)
		return null
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if nk == null:
		var msg_nk := "FightBackend.compile_build_file: pack_constants failed"
		if errors is Array:
			(errors as Array).append(msg_nk)
		else:
			push_error(msg_nk)
		return null
	var res: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, build_file)
	if bool(res.get("ok", false)):
		return res["handle"] as RefCounted
	var reason: String = str(res.get("reason", "unknown"))
	if errors is Array:
		(errors as Array).append(reason)
	else:
		push_error("NativeFightPack: compile_build_file refused: %s" % reason)
	return null


## Runs one 1v1 fight directly from pre-packed [code]NativeProfile[/code] handles [param na], [param nb]
## and a pre-packed [code]NativeConstants[/code] handle [param nk].
## Returns the raw native result [Dictionary] (which contains a non-empty [code]"error"[/code] key on failure).
static func run_native_handles(na: RefCounted, nb: RefCounted, nk: RefCounted, fight_seed: int,
		order: int = Fight.Order.COIN, setup: Dictionary = {}, log_enabled: bool = false) -> Dictionary:
	if not NativeFightPack.is_native_profile(na) or not NativeFightPack.is_native_profile(nb):
		return {"error": "FightBackend.run_native_handles: na and nb must be valid NativeProfile handles"}
	if nk == null:
		return {"error": "FightBackend.run_native_handles: nk must be non-null"}
	if not is_native_available():
		return {"error": "FightBackend.run_native_handles: FightCore GDExtension is not loaded"}
	var core: Object = get_core()
	if core == null:
		return {"error": "FightBackend.run_native_handles: ClassDB.instantiate(&\"FightCore\") returned null"}
	var err_a: String = str((na as Object).call(&"get_error"))
	if err_a != "":
		return {"error": "FightBackend.run_native_handles: side A handle has error: %s" % err_a}
	var err_b: String = str((nb as Object).call(&"get_error"))
	if err_b != "":
		return {"error": "FightBackend.run_native_handles: side B handle has error: %s" % err_b}
	var norm_setup: Dictionary = NativeFightPack.setup_to_dict(setup)
	var fixed_order: bool = order == int(Fight.Order.FIXED)
	var raw_var: Variant = core.call(&"run", na, nb, nk, fight_seed, fixed_order, norm_setup, log_enabled)
	if not (raw_var is Dictionary):
		return {"error": "FightBackend.run_native_handles: FightCore.run returned non-Dictionary"}
	return raw_var as Dictionary


## Runs [param seeds].size() pair fights in a single native C++17 [code]std::thread[/code] batch call.
## Each entry in [param a_profiles] and [param b_profiles] may be either a [FighterProfile] or a pre-packed
## [code]NativeProfile[/code] handle; each unique entry is packed/deduplicated once before crossing into C++.
## Returns a [PackedFloat64Array] of scores for side A (1.0 / 0.5 / 0.0, or -1.0 for cancelled slots),
## or an empty array on error.
static func run_pairs_batch(a_profiles: Array, b_profiles: Array, seeds: PackedInt64Array, as_a: PackedByteArray,
		k: CombatConstants, threads: int = 0, cancel: RefCounted = null) -> PackedFloat64Array:
	var n: int = seeds.size()
	if n == 0:
		return PackedFloat64Array()
	if a_profiles.size() != n or b_profiles.size() != n or as_a.size() != n:
		push_error("FightBackend.run_pairs_batch: input array lengths mismatch")
		return PackedFloat64Array()
	if k == null or not is_native_available():
		push_error("FightBackend.run_pairs_batch: constants or FightCore unavailable")
		return PackedFloat64Array()
	var core: Object = get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if core == null or nk == null:
		push_error("FightBackend.run_pairs_batch: failed to pack constants")
		return PackedFloat64Array()
	var packed_profiles: Array = []
	var id_to_idx: Dictionary = {}
	var a_idx := PackedInt32Array()
	var b_idx := PackedInt32Array()
	a_idx.resize(n)
	b_idx.resize(n)
	for i in n:
		var pa_v: Variant = a_profiles[i]
		var pb_v: Variant = b_profiles[i]
		var ia: int = _dedup_pack_profile(core, nk, k, pa_v, id_to_idx, packed_profiles)
		var ib: int = _dedup_pack_profile(core, nk, k, pb_v, id_to_idx, packed_profiles)
		if ia < 0 or ib < 0:
			return PackedFloat64Array()
		a_idx[i] = ia
		b_idx[i] = ib
	var eff_threads: int = _effective_batch_threads(threads)
	var res_v: Variant = core.call(&"run_pairs_batch", nk, packed_profiles, a_idx, b_idx, seeds, as_a, eff_threads, cancel)
	if res_v is PackedFloat64Array:
		return res_v as PackedFloat64Array
	push_error("FightBackend.run_pairs_batch: unexpected return type from FightCore")
	return PackedFloat64Array()


## Runs a wave of ladder panel searches in a single native C++17 [code]std::thread[/code] batch call.
## Each entry in [param jobs] is a Dictionary: [code]{profile: FighterProfile or NativeProfile, id: String,
## realm: int, warm: bool, start_k: int, coarse: bool, counts: Dictionary}[/code]. Returns an Array parallel to
## [param jobs], where each completed entry is [code]{result: {base, probes, fights}, counts: Dictionary}[/code]
## and cancelled entries are empty Dictionaries.
static func run_panels_batch(jobs: Array, ladder: RatingLadder, knobs: Dictionary, game_seed: int, season: int,
		k: CombatConstants, threads: int = 0, cancel: RefCounted = null) -> Array:
	var n: int = jobs.size()
	if n == 0:
		return []
	if ladder == null or k == null or not is_native_available():
		push_error("FightBackend.run_panels_batch: ladder, constants, or FightCore unavailable")
		return []
	var core: Object = get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if core == null or nk == null:
		push_error("FightBackend.run_panels_batch: failed to pack constants")
		return []
	var nl: RefCounted = NativeFightPack.pack_ladder_cached(core, nk, k, ladder)
	if nl == null:
		push_error("FightBackend.run_panels_batch: failed to pack ladder")
		return []
	var native_jobs: Array = []
	native_jobs.resize(n)
	for i in n:
		var jd: Dictionary = jobs[i] as Dictionary
		var prof_v: Variant = jd.get("profile")
		var handle: RefCounted = null
		if NativeFightPack.is_native_profile(prof_v):
			var np_err: String = str((prof_v as Object).call(&"get_error"))
			if np_err != "":
				push_error("FightBackend.run_panels_batch: NativeProfile error for job %d: %s" % [i, np_err])
				return []
			handle = prof_v as RefCounted
		elif prof_v is FighterProfile:
			var packed_p: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_v as FighterProfile)
			if not bool(packed_p.get("ok", false)):
				push_error("FightBackend.run_panels_batch: profile refused for job %d: %s" % [i, str(packed_p.get("reason", "unknown"))])
				return []
			handle = packed_p["handle"] as RefCounted
		else:
			push_error("FightBackend.run_panels_batch: missing FighterProfile/NativeProfile in job %d" % i)
			return []
		native_jobs[i] = {
			"profile": handle,
			"id": str(jd.get("id", "")),
			"realm": int(jd.get("realm", 0)),
			"warm": bool(jd.get("warm", false)),
			"start_k": int(jd.get("start_k", 0)),
			"coarse": bool(jd.get("coarse", false)),
			"counts": jd.get("counts", {}),
		}
	var eff_threads: int = _effective_batch_threads(threads)
	var res_v: Variant = core.call(&"run_panels_batch", nk, nl, native_jobs, knobs, game_seed, season, eff_threads, cancel)
	if res_v is Array:
		return res_v as Array
	push_error("FightBackend.run_panels_batch: unexpected return type from FightCore")
	return []


## Runs [param seeds].size() Market Auction mirror duels in a single native C++17 [code]std::thread[/code] batch call.
## Each entry in [param a_profiles] and [param b_profiles] may be either a [FighterProfile] or a pre-packed
## [code]NativeProfile[/code] handle.
## Returns [code]{win_codes: PackedByteArray, a_hp_frac: PackedFloat64Array, b_hp_frac: PackedFloat64Array}[/code]
## where win_code is [code]0 = "A", 1 = "B", 2 = "D", 255 = skipped/cancelled[/code], or an empty Dictionary on error.
static func run_mirrors_batch(a_profiles: Array, b_profiles: Array, seeds: PackedInt64Array, swap_sides: PackedByteArray,
		k: CombatConstants, threads: int = 0, cancel: RefCounted = null) -> Dictionary:
	var n: int = seeds.size()
	if n == 0:
		return {"win_codes": PackedByteArray(), "a_hp_frac": PackedFloat64Array(), "b_hp_frac": PackedFloat64Array()}
	if a_profiles.size() != n or b_profiles.size() != n or swap_sides.size() != n:
		push_error("FightBackend.run_mirrors_batch: input array lengths mismatch")
		return {}
	if k == null or not is_native_available():
		push_error("FightBackend.run_mirrors_batch: constants or FightCore unavailable")
		return {}
	var core: Object = get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if core == null or nk == null:
		push_error("FightBackend.run_mirrors_batch: failed to pack constants")
		return {}
	var packed_profiles: Array = []
	var id_to_idx: Dictionary = {}
	var a_idx := PackedInt32Array()
	var b_idx := PackedInt32Array()
	a_idx.resize(n)
	b_idx.resize(n)
	for i in n:
		var pa_v: Variant = a_profiles[i]
		var pb_v: Variant = b_profiles[i]
		var ia: int = _dedup_pack_profile(core, nk, k, pa_v, id_to_idx, packed_profiles)
		var ib: int = _dedup_pack_profile(core, nk, k, pb_v, id_to_idx, packed_profiles)
		if ia < 0 or ib < 0:
			return {}
		a_idx[i] = ia
		b_idx[i] = ib
	var eff_threads: int = _effective_batch_threads(threads)
	var res_v: Variant = core.call(&"run_mirrors_batch", nk, packed_profiles, a_idx, b_idx, seeds, swap_sides, eff_threads, cancel)
	if res_v is Dictionary:
		return res_v as Dictionary
	push_error("FightBackend.run_mirrors_batch: unexpected return type from FightCore")
	return {}


static func _effective_batch_threads(threads: int) -> int:
	if threads <= 0 and OS.get_environment(RatingWorkerPool.WORKER_ENV_VAR) == "1":
		return 1
	return threads


static func _dedup_pack_profile(core: Object, nk: RefCounted, k: CombatConstants, prof_v: Variant,
		id_to_idx: Dictionary, packed_profiles: Array) -> int:
	if NativeFightPack.is_native_profile(prof_v):
		var obj: Object = prof_v as Object
		var pid_np: int = obj.get_instance_id()
		if id_to_idx.has(pid_np):
			return int(id_to_idx[pid_np])
		var np_err: String = str(obj.call(&"get_error"))
		if np_err != "":
			push_error("FightBackend: NativeProfile handle has error (%s)" % np_err)
			return -1
		var idx_np: int = packed_profiles.size()
		packed_profiles.append(prof_v)
		id_to_idx[pid_np] = idx_np
		return idx_np
	if not (prof_v is FighterProfile):
		push_error("FightBackend: null or non-FighterProfile/NativeProfile entry")
		return -1
	var prof: FighterProfile = prof_v as FighterProfile
	var pid: int = prof.get_instance_id()
	if id_to_idx.has(pid):
		return int(id_to_idx[pid])
	var packed: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof)
	if not bool(packed.get("ok", false)):
		push_error("FightBackend: profile pack refused (%s)" % str(packed.get("reason", "unknown")))
		return -1
	var idx: int = packed_profiles.size()
	packed_profiles.append(packed["handle"])
	id_to_idx[pid] = idx
	return idx


static func _resolve_from_env() -> Kind:
	var cli_found: int = -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(CLI_ARG_PREFIX):
			var raw_val: String = arg.substr(CLI_ARG_PREFIX.length())
			var parsed: int = parse_kind(raw_val)
			if parsed >= 0:
				cli_found = parsed
			elif raw_val.strip_edges().to_lower() != "gdscript":
				push_warning("FightBackend: unknown %s value '%s'; ignoring" % [CLI_ARG_PREFIX, raw_val])
	if cli_found >= 0:
		return _int_to_kind(cli_found)
	if ProjectSettings.has_setting(SETTING_KEY):
		var setting_val: String = str(ProjectSettings.get_setting(SETTING_KEY, ""))
		var parsed_setting: int = parse_kind(setting_val)
		if parsed_setting >= 0:
			return _int_to_kind(parsed_setting)
		var norm_setting: String = setting_val.strip_edges().to_lower()
		if norm_setting != "" and norm_setting != "gdscript":
			push_warning("FightBackend: unknown project setting %s value '%s'; using default" % [SETTING_KEY, setting_val])
	return DEFAULT_KIND


static func _int_to_kind(v: int) -> Kind:
	match v:
		int(Kind.AUTO):
			return Kind.AUTO
		_:
			return Kind.NATIVE
