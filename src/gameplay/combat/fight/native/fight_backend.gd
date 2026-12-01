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
## Logs an explicit error and returns [code]null[/code] if the GDExtension is unavailable or the native run fails.
static func run(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int,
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
## Returns [code]{"ok": true, "result": FightResult, "raw": Dictionary}[/code] or
## [code]{"ok": false, "reason": String}[/code].
static func run_native_strict(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int,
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
	var pa: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, a)
	if not bool(pa.get("ok", false)):
		return {"ok": false, "reason": "side A refused: %s" % str(pa.get("reason", "unknown"))}
	var pb: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, b)
	if not bool(pb.get("ok", false)):
		return {"ok": false, "reason": "side B refused: %s" % str(pb.get("reason", "unknown"))}
	var norm_setup: Dictionary = NativeFightPack.setup_to_dict(setup)
	var fixed_order: bool = order == int(Fight.Order.FIXED)
	var raw_var: Variant = core.call(&"run", pa["handle"], pb["handle"], nk, fight_seed, fixed_order, norm_setup, log_enabled)
	if not (raw_var is Dictionary):
		return {"ok": false, "reason": "FightCore.run returned non-Dictionary"}
	var raw: Dictionary = raw_var as Dictionary
	if raw.has("error") and str(raw["error"]) != "":
		return {"ok": false, "reason": str(raw["error"])}
	var unpacked: FightResult = NativeFightUnpack.to_fight_result(raw, a, b)
	if unpacked == null:
		return {"ok": false, "reason": "NativeFightUnpack.to_fight_result failed"}
	return {"ok": true, "result": unpacked, "raw": raw}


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
