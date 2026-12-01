class_name FightBackend
extends RefCounted
## Single backend selector for 1v1 combat resolution (ADR-0015 Decisions 7 and 8).
##
## Resolves once per process in strict precedence order:
## 1. CLI user argument [code]--fight-backend=auto|native|gdscript[/code]
## 2. Project setting [code]combat/fight_backend[/code]
## 3. [constant DEFAULT_KIND] ([constant Kind.AUTO] — native when the DLL is present, automatic fallback to GDScript when absent)
##
## Never names [code]FightCore[/code], [code]NativeConstants[/code], or [code]NativeProfile[/code] as GDScript
## type identifiers: all native discovery and invocation go through [ClassDB] and [method Object.call], so a
## missing DLL never triggers a GDScript parse error.

enum Kind { AUTO, NATIVE, GDSCRIPT }

## Project setting key checked after CLI user args (ADR-0015 Decision 7).
const SETTING_KEY := "combat/fight_backend"
## CLI user-arg prefix (passed after `--` to the main app and rating workers).
const CLI_ARG_PREFIX := "--fight-backend="
## Default backend (ADR-0015 Migration Plan step 7: native automatically when the DLL is present,
## automatic fallback to GDScript when absent).
const DEFAULT_KIND: Kind = Kind.AUTO

static var _resolved_cached: bool = false
static var _resolved_kind: Kind = DEFAULT_KIND
static var _override_kind: int = -1
static var _warned_fallback: bool = false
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


## Resets cached backend resolution, fallback warning latch, cached [code]FightCore[/code] instance,
## and weak packing caches. Intended for unit/integration tests.
static func reset_for_tests() -> void:
	_state_mutex.lock()
	_resolved_cached = false
	_resolved_kind = DEFAULT_KIND
	_override_kind = -1
	_warned_fallback = false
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


## Returns the canonical string name ([code]"auto"[/code], [code]"native"[/code], [code]"gdscript"[/code]) for [param kind].
static func kind_name(kind: Kind) -> String:
	match kind:
		Kind.AUTO:
			return "auto"
		Kind.NATIVE:
			return "native"
		_:
			return "gdscript"


## Parses a backend name string into [enum Kind], or returns [code]-1[/code] if unrecognized.
static func parse_kind(raw: String) -> int:
	match raw.strip_edges().to_lower():
		"auto":
			return int(Kind.AUTO)
		"native":
			return int(Kind.NATIVE)
		"gdscript":
			return int(Kind.GDSCRIPT)
		_:
			return -1


## Returns the concrete backend name ([code]"native"[/code] or [code]"gdscript"[/code]) that this process
## would run for [method resolved], suitable for forwarding to rating worker processes (ADR-0015 Decision 8).
static func effective_name() -> String:
	var k: Kind = resolved()
	if k == Kind.NATIVE or (k == Kind.AUTO and is_native_available()):
		return "native"
	return "gdscript"


## Runs one 1v1 fight through the selected backend and returns a [FightResult].
## - [constant Kind.GDSCRIPT]: executes [Fight] directly.
## - [constant Kind.NATIVE]: errors and returns [code]null[/code] if the DLL is missing; falls back to GDScript
##   for that fight only (logging an error) if the packer refuses a profile (ADR-0015 Decision 7).
## - [constant Kind.AUTO]: uses native when available, otherwise logs one warning per process and runs GDScript.
static func run(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int,
		order: int = Fight.Order.COIN, setup: Dictionary = {}, log_enabled: bool = false,
		force_kind: int = -1) -> FightResult:
	if a == null or b == null or k == null:
		push_error("FightBackend.run: a, b, and k must be non-null")
		return null
	var effective: Kind = _int_to_kind(force_kind) if force_kind >= 0 else resolved()
	match effective:
		Kind.GDSCRIPT:
			return _run_gdscript(a, b, k, fight_seed, order, setup, log_enabled)
		Kind.NATIVE:
			if not is_native_available():
				push_error("FightBackend: forced native backend requested but FightCore GDExtension is not loaded")
				return null
			var strict_res: Dictionary = run_native_strict(a, b, k, fight_seed, order, setup, log_enabled)
			if bool(strict_res.get("ok", false)):
				return strict_res["result"] as FightResult
			push_error("FightBackend: native fight refused (%s); falling back to GDScript for this fight" % str(strict_res.get("reason", "unknown")))
			return _run_gdscript(a, b, k, fight_seed, order, setup, log_enabled)
		Kind.AUTO:
			if not is_native_available():
				var should_warn: bool = false
				_state_mutex.lock()
				if not _warned_fallback:
					_warned_fallback = true
					should_warn = true
				_state_mutex.unlock()
				if should_warn:
					push_warning("FightBackend: FightCore GDExtension is not loaded; falling back to GDScript backend")
				return _run_gdscript(a, b, k, fight_seed, order, setup, log_enabled)
			var auto_res: Dictionary = run_native_strict(a, b, k, fight_seed, order, setup, log_enabled)
			if bool(auto_res.get("ok", false)):
				return auto_res["result"] as FightResult
			push_error("FightBackend: native fight refused (%s); falling back to GDScript for this fight" % str(auto_res.get("reason", "unknown")))
			return _run_gdscript(a, b, k, fight_seed, order, setup, log_enabled)
	return _run_gdscript(a, b, k, fight_seed, order, setup, log_enabled)


## Runs a fight strictly on the native backend with no GDScript fallback, for tests that inspect pack
## refusals or raw native dictionaries directly.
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


static func _run_gdscript(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int,
		order: int, setup: Dictionary, log_enabled: bool) -> FightResult:
	var ord: Fight.Order = Fight.Order.FIXED if order == int(Fight.Order.FIXED) else Fight.Order.COIN
	var f := Fight.new(a, b, k, fight_seed, ord, log_enabled)
	if not setup.is_empty():
		var norm: Dictionary = NativeFightPack.setup_to_dict(setup)
		f.no_heal = bool(norm["no_heal"])
		for tag in (norm["tags"] as PackedStringArray):
			if not f.tags.has(tag):
				f.tags.append(tag)
		var hp_share: float = float(norm["start_health_share"])
		var qi_share: float = float(norm["start_qi_share"])
		if hp_share != 1.0 or qi_share != 1.0:
			f.a.hp = f.a.hp_max * hp_share
			f.a.qi = f.a.qi_use() * qi_share
	return f.run()


static func _resolve_from_env() -> Kind:
	var cli_found: int = -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(CLI_ARG_PREFIX):
			var raw_val: String = arg.substr(CLI_ARG_PREFIX.length())
			var parsed: int = parse_kind(raw_val)
			if parsed >= 0:
				cli_found = parsed
			else:
				push_warning("FightBackend: unknown %s value '%s'; ignoring" % [CLI_ARG_PREFIX, raw_val])
	if cli_found >= 0:
		return _int_to_kind(cli_found)
	if ProjectSettings.has_setting(SETTING_KEY):
		var setting_val: String = str(ProjectSettings.get_setting(SETTING_KEY, ""))
		var parsed_setting: int = parse_kind(setting_val)
		if parsed_setting >= 0:
			return _int_to_kind(parsed_setting)
		if setting_val.strip_edges() != "":
			push_warning("FightBackend: unknown project setting %s value '%s'; using default" % [SETTING_KEY, setting_val])
	return DEFAULT_KIND


static func _int_to_kind(v: int) -> Kind:
	match v:
		int(Kind.AUTO):
			return Kind.AUTO
		int(Kind.NATIVE):
			return Kind.NATIVE
		_:
			return Kind.GDSCRIPT
