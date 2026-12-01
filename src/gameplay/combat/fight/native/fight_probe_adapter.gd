class_name FightProbeAdapter
extends RefCounted
## Thin GDScript test helper wrapping the debug-only native [code]FightProbe[/code] GDExtension class
## (ADR-0015 Decision 6b).
##
## Never names [code]FightProbe[/code], [code]FightCore[/code], [code]NativeConstants[/code], or
## [code]NativeProfile[/code] as GDScript type identifiers: discovery uses [method ClassDB.class_exists] and
## all invocations use [method Object.call] / [method Object.callv] so release builds (where the probe is not
## compiled) and missing-DLL runs parse cleanly.

const SIDE_A := 0
const SIDE_B := 1

var _probe: Object = null
var _a_profile: FighterProfile = null
var _b_profile: FighterProfile = null
var _last_error: String = ""


## Returns true when the debug-only [code]FightProbe[/code] class is registered in [ClassDB].
static func is_available() -> bool:
	return ClassDB.class_exists(&"FightProbe")


## Creates and initializes a [FightProbeAdapter] for two compiled fighters and [CombatConstants].
## Returns [code]null[/code] if [code]FightProbe[/code] or [code]FightCore[/code] is unavailable,
## or if packing either profile fails.
static func create(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int = 3,
		order: int = Fight.Order.FIXED, setup: Dictionary = {}, log_enabled: bool = false) -> FightProbeAdapter:
	if not is_available() or not FightBackend.is_native_available():
		return null
	if a == null or b == null or k == null:
		push_error("FightProbeAdapter.create: a, b, and k must be non-null")
		return null
	var core: Object = FightBackend.get_core()
	if core == null:
		return null
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	if nk == null:
		return null
	var pa: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, a)
	if not bool(pa.get("ok", false)):
		push_error("FightProbeAdapter.create: side A pack refused: %s" % str(pa.get("reason", "unknown")))
		return null
	var pb: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, b)
	if not bool(pb.get("ok", false)):
		push_error("FightProbeAdapter.create: side B pack refused: %s" % str(pb.get("reason", "unknown")))
		return null

	var adapter := FightProbeAdapter.new()
	adapter._a_profile = a
	adapter._b_profile = b
	var probe_obj: Object = ClassDB.instantiate(&"FightProbe")
	if probe_obj == null:
		push_error("FightProbeAdapter.create: ClassDB.instantiate(&\"FightProbe\") returned null")
		return null
	var norm_setup: Dictionary = NativeFightPack.setup_to_dict(setup)
	var fixed_order: bool = order == int(Fight.Order.FIXED)
	var init_ok: bool = adapter._init_probe(probe_obj, pa["handle"] as RefCounted, pb["handle"] as RefCounted,
			nk, fight_seed, fixed_order, norm_setup, log_enabled)
	if not init_ok:
		push_error("FightProbeAdapter.create: %s" % adapter._last_error)
		return null
	adapter._probe = probe_obj
	return adapter


## Returns true if this adapter wraps an initialized native [code]FightProbe[/code] instance.
func is_valid() -> bool:
	return _probe != null


## Returns the underlying native [code]FightProbe[/code] [Object] (or [code]null[/code]).
func raw_probe() -> Object:
	return _probe


## Returns the last adapter or native probe error message, or [code]""[/code] if none occurred.
func get_last_error() -> String:
	if _last_error != "":
		return _last_error
	if _probe != null and _probe.has_method(&"get_error"):
		return str(_probe.call(&"get_error"))
	return ""


## Generic forwarding helper for invoking any bound method on the native [code]FightProbe[/code].
func call_probe(method: StringName, args: Array = []) -> Variant:
	if _probe == null:
		_last_error = "probe is not initialized"
		push_error("FightProbeAdapter.%s: %s" % [str(method), _last_error])
		return null
	if not _probe.has_method(method):
		_last_error = "FightProbe has no method '%s'" % str(method)
		push_error("FightProbeAdapter.%s: %s" % [str(method), _last_error])
		return null
	return _probe.callv(method, args)


## Returns the probe's current fight time in milliseconds.
func get_t() -> int:
	var v: Variant = call_probe(&"get_t")
	return int(v) if v != null else 0


## Sets the probe's current fight time in milliseconds.
func set_t(t_ms: int) -> void:
	call_probe(&"set_t", [t_ms])


## Sets the probe's [code]no_heal[/code] flag.
func set_no_heal(v: bool) -> void:
	call_probe(&"set_no_heal", [v])


## Runs the remaining fight to completion and unpacks the result into a [FightResult].
func run() -> FightResult:
	var raw: Dictionary = run_raw()
	if raw.is_empty():
		return null
	return NativeFightUnpack.to_fight_result(raw, _a_profile, _b_profile)


## Runs the remaining fight to completion and returns the raw native result Dictionary.
func run_raw() -> Dictionary:
	var v: Variant = call_probe(&"run")
	return v as Dictionary if v is Dictionary else {}


## Executes one pulse step for [param side] ([constant SIDE_A] or [constant SIDE_B]).
func pulse(side: int) -> void:
	call_probe(&"pulse", [side])


## Executes one act step for [param side] ([constant SIDE_A] or [constant SIDE_B]).
func act(side: int) -> void:
	call_probe(&"act", [side])


## Updates cast extra wards for [param side] at the current probe time.
func cast_wards(side: int) -> void:
	call_probe(&"cast_wards", [side])


## Runs the defeat check step at the current probe time.
func defeat_check() -> void:
	call_probe(&"defeat_check")


## Runs escape channel resolution at the current probe time.
func escape_rolls() -> void:
	call_probe(&"escape_rolls")


## Executes one direct hit from [param att] into [param dfn] and returns health removed.
func hit(att: int, dfn: int, c: float, dtype: String, art_slot: int = -1, kind: String = "art",
		trig: bool = false) -> float:
	var v: Variant = call_probe(&"hit", [att, dfn, c, dtype, art_slot, kind, trig])
	return float(v) if v != null else 0.0


## Runs the defence path directly for a damage [param amount] of [param dtype] and returns health removed.
func defend(att: int, dfn: int, amount: float, dtype: String, art_slot: int = -1, is_tick: bool = false,
		is_companion: bool = false) -> float:
	var v: Variant = call_probe(&"defend", [att, dfn, amount, dtype, art_slot, is_tick, is_companion])
	return float(v) if v != null else 0.0


## Queries active extra wards on [param side] for [param dtype] on [param hit_id].
func extra_wards(side: int, dtype: String, hit_id: int, is_companion: bool = false) -> Dictionary:
	var v: Variant = call_probe(&"extra_wards", [side, dtype, hit_id, is_companion])
	return v as Dictionary if v is Dictionary else {}


## Deals one damage-over-time tick from [param src] onto [param tgt] and returns health removed.
func tick(src: int, tgt: int, amount: float, dtype: String, sid: String) -> float:
	var v: Variant = call_probe(&"tick", [src, tgt, amount, dtype, sid])
	return float(v) if v != null else 0.0


## Executes a soul art hit from [param att] into [param dfn] using [param art_slot] and returns health removed.
func soul_hit(att: int, dfn: int, art_slot: int) -> float:
	var v: Variant = call_probe(&"soul_hit", [att, dfn, art_slot])
	return float(v) if v != null else 0.0


## Heals [param side] by [param amount] (optionally tagged with [param source]) and returns health gained.
func heal(side: int, amount: float, source: String = "", ignore_taken: bool = false) -> float:
	var v: Variant = call_probe(&"heal", [side, amount, source, ignore_taken])
	return float(v) if v != null else 0.0


## Cleanses up to [param n] debuff stacks (optionally restricted to [param el]) from [param side] and returns stacks removed.
func cleanse(side: int, n: int, el: String = "") -> float:
	var v: Variant = call_probe(&"cleanse", [side, n, el])
	return float(v) if v != null else 0.0


## Grants [param n] stacks of [param element] for [param dur] seconds from [param src] onto [param dst].
func add_stacks(src: int, dst: int, element: String, n: float, dur: float, is_buff: bool,
		mark: String = "") -> void:
	call_probe(&"add_stacks", [src, dst, element, n, dur, is_buff, mark])


## Applies a status dictionary ([code]{"id", "stacks", "chance", "extra"}[/code]) from [param src] onto [param dst].
func apply_status(src: int, dst: int, spec: Dictionary) -> bool:
	var v: Variant = call_probe(&"apply_status", [src, dst, spec])
	return bool(v) if v != null else false


## Convenience wrapper converting a GDScript [StatusSpec] to a dictionary and calling [method apply_status].
func apply_status_spec(src: int, dst: int, spec: StatusSpec) -> bool:
	if spec == null:
		return false
	var extra: Dictionary = {}
	for key in spec.extra:
		extra[str(key)] = spec.extra[key]
	return apply_status(src, dst, {
		"id": spec.id,
		"stacks": spec.stacks,
		"chance": spec.chance,
		"extra": extra,
	})


## Returns the evade chance of [param dfn] against [param att].
func evade_chance(att: int, dfn: int) -> float:
	var v: Variant = call_probe(&"evade_chance", [att, dfn])
	return float(v) if v != null else 0.0


## Returns the crit chance of [param att] against [param dfn].
func crit_chance(att: int, dfn: int) -> float:
	var v: Variant = call_probe(&"crit_chance", [att, dfn])
	return float(v) if v != null else 0.0


## Returns the cooldown slow factor of [param side] (1.0 when unslowed).
func slow(side: int) -> float:
	var v: Variant = call_probe(&"slow", [side])
	return float(v) if v != null else 1.0


## Returns the effective damage layer multiplier M for [param side] (optionally for [param art_slot]).
func layers_m(side: int, art_slot: int = -1) -> float:
	var v: Variant = call_probe(&"layers_m", [side, art_slot])
	return float(v) if v != null else 0.0


## Attempts to pay the cost of [param art_slot] on [param side].
func pay(side: int, art_slot: int) -> bool:
	var v: Variant = call_probe(&"pay", [side, art_slot])
	return bool(v) if v != null else false


## Returns the full state snapshot dictionary for [param side].
func get_side_state(side: int) -> Dictionary:
	var v: Variant = call_probe(&"get_side_state", [side])
	return v as Dictionary if v is Dictionary else {}


## Reads a named scalar/array/dictionary field from [param side]'s native state snapshot.
func get_side_field(side: int, field: String) -> Variant:
	var st: Dictionary = get_side_state(side)
	return st.get(field)


## Writes a named scalar field on [param side]'s native state via its dedicated setter.
func set_side_field(side: int, field: String, value: Variant) -> void:
	match field:
		"hp":
			call_probe(&"set_side_hp", [side, float(value)])
		"qi":
			call_probe(&"set_side_qi", [side, float(value)])
		"basic_ready":
			call_probe(&"set_side_basic_ready", [side, int(value)])
		"body_bar":
			call_probe(&"set_side_body_bar", [side, float(value)])
		_:
			_last_error = "FightProbeAdapter.set_side_field: unsupported field '%s'" % field
			push_error(_last_error)


## Reads [param side]'s current health.
func get_hp(side: int) -> float:
	return float(get_side_field(side, "hp"))


## Sets [param side]'s current health.
func set_hp(side: int, value: float) -> void:
	call_probe(&"set_side_hp", [side, value])


## Reads [param side]'s maximum health.
func get_hp_max(side: int) -> float:
	return float(get_side_field(side, "hp_max"))


## Reads [param side]'s current linh lực.
func get_qi(side: int) -> float:
	return float(get_side_field(side, "qi"))


## Sets [param side]'s current linh lực.
func set_qi(side: int, value: float) -> void:
	call_probe(&"set_side_qi", [side, value])


## Reads [param side]'s base linh lực.
func get_qi_base(side: int) -> float:
	return float(get_side_field(side, "qi_base"))


## Reads [param side]'s live maximum linh lực (including Water buff stacks).
func get_qi_max(side: int) -> float:
	return float(get_side_field(side, "qi_max"))


## Sets [param side]'s body shield bar value.
func set_body_bar(side: int, value: float) -> void:
	call_probe(&"set_side_body_bar", [side, value])


## Sets [param side]'s [code]protect_swap[/code] guard for [param element] (used to test Option A debuff batch-merge guard).
func set_protect_swap(side: int, element: String, swap_buff: bool) -> void:
	call_probe(&"set_side_protect_swap", [side, element, swap_buff])


## Reads the next ready time (ms) of [param art_slot] on [param side].
func get_art_ready(side: int, art_slot: int) -> int:
	var ready_v: Variant = get_side_field(side, "ready")
	if ready_v is PackedInt64Array:
		var ready_arr: PackedInt64Array = ready_v
		if art_slot >= 0 and art_slot < ready_arr.size():
			return ready_arr[art_slot]
	return 0


## Sets the next ready time (ms) of [param art_slot] on [param side].
func set_art_ready(side: int, art_slot: int, t_ms: int) -> void:
	call_probe(&"set_side_ready", [side, art_slot, t_ms])


## Reads the firing tally of [param art_slot] on [param side].
func get_art_fired(side: int, art_slot: int) -> int:
	var fired_v: Variant = get_side_field(side, "fired")
	if fired_v is PackedInt32Array:
		var fired_arr: PackedInt32Array = fired_v
		if art_slot >= 0 and art_slot < fired_arr.size():
			return fired_arr[art_slot]
	return 0


## Reads the next basic-attack ready time (ms) of [param side].
func get_basic_ready(side: int) -> int:
	return int(get_side_field(side, "basic_ready"))


## Sets the next basic-attack ready time (ms) of [param side].
func set_basic_ready(side: int, t_ms: int) -> void:
	call_probe(&"set_side_basic_ready", [side, t_ms])


## Reads the live stack count of status [param sid] on [param side] (0.0 when absent).
func get_status_stacks(side: int, sid: String) -> float:
	var sts: Dictionary = get_side_state(side).get("statuses", {}) as Dictionary
	if not sts.has(sid):
		return 0.0
	return float((sts[sid] as Dictionary).get("stacks", 0.0))


## Reads the expiry time (ms, -1 for none) of status [param sid] on [param side].
func get_status_until(side: int, sid: String) -> int:
	var sts: Dictionary = get_side_state(side).get("statuses", {}) as Dictionary
	if not sts.has(sid):
		return -1
	return int((sts[sid] as Dictionary).get("until", -1))


## Returns true if status [param sid] is currently active on [param side].
func has_status(side: int, sid: String) -> bool:
	var sts: Dictionary = get_side_state(side).get("statuses", {}) as Dictionary
	return sts.has(sid)


## Returns the number of active statuses on [param side].
func get_status_count(side: int) -> int:
	var sts: Dictionary = get_side_state(side).get("statuses", {}) as Dictionary
	return sts.size()


## Returns the number of live buff stack batches on [param side].
func get_buff_count(side: int) -> int:
	var arr: Array = get_side_state(side).get("buffs", []) as Array
	return arr.size()


## Returns the number of live debuff stack batches on [param side].
func get_debuff_count(side: int) -> int:
	var arr: Array = get_side_state(side).get("debuffs", []) as Array
	return arr.size()


## Returns a snapshot dictionary for buff batch [param idx] on [param side].
func get_buff_batch(side: int, idx: int) -> Dictionary:
	var arr: Array = get_side_state(side).get("buffs", []) as Array
	if idx >= 0 and idx < arr.size() and arr[idx] is Dictionary:
		return arr[idx] as Dictionary
	return {}


## Returns a snapshot dictionary for debuff batch [param idx] on [param side].
func get_debuff_batch(side: int, idx: int) -> Dictionary:
	var arr: Array = get_side_state(side).get("debuffs", []) as Array
	if idx >= 0 and idx < arr.size() and arr[idx] is Dictionary:
		return arr[idx] as Dictionary
	return {}


## Returns the buff stat sum for [param key] on [param side].
func bsum(side: int, key: String) -> float:
	var v: Variant = call_probe(&"bsum", [side, key])
	return float(v) if v != null else 0.0


## Returns the debuff stat sum for [param key] on [param side].
func dsum(side: int, key: String) -> float:
	var v: Variant = call_probe(&"dsum", [side, key])
	return float(v) if v != null else 0.0


## Returns the number of active ward shields on [param side].
func get_shield_count(side: int) -> int:
	var arr: Array = get_side_state(side).get("wshields", []) as Array
	return arr.size()


## Reads the remaining bar value of ward shield [param idx] on [param side].
func get_shield_left(side: int, idx: int) -> float:
	var arr: Array = get_side_state(side).get("wshields", []) as Array
	if idx >= 0 and idx < arr.size() and arr[idx] is Dictionary:
		return float((arr[idx] as Dictionary).get("left", 0.0))
	return 0.0


## Sets the remaining bar value of ward shield [param idx] on [param side].
func set_shield_left(side: int, idx: int, value: float) -> void:
	call_probe(&"set_side_shield_left", [side, idx, value])


## Returns the raw sim-format log rows recorded by the probe so far.
func raw_log() -> Array:
	var v: Variant = call_probe(&"log_rows")
	return v as Array if v is Array else []


## Returns the probe's log rows so far unpacked into [FightLogRow] objects.
func log_rows() -> Array[FightLogRow]:
	return NativeFightUnpack.to_log_rows(raw_log())


## Queries the Effect modifier sum for stat [param key] on [param side] in optional context [param ctx].
func m(side: int, key: String, ctx: Dictionary = {}) -> float:
	var v: Variant = call_probe(&"m", [side, key, ctx])
	return float(v) if v != null else 0.0


## Reads a duel reading ([code]composed[/code], [code]composed_time[/code], [code]pressing[/code],
## [code]foe_pressed[/code], [code]since_act[/code], [code]field_up[/code], [code]broken[/code], [code]wounded[/code])
## for [param side].
func reading(side: int, key: String) -> float:
	var v: Variant = call_probe(&"reading", [side, key])
	return float(v) if v != null else 0.0


## Returns total [param pool] ([code]"hp"[/code] or [code]"qi"[/code]) lost by [param side] over the last
## [param window_ms] milliseconds.
func lost_last(side: int, pool: String, window_ms: int) -> float:
	var v: Variant = call_probe(&"lost_last", [side, pool, window_ms])
	return float(v) if v != null else 0.0


## Returns the fight-hour charge count for charge counter [param cid] on [param side].
func charge_hours(side: int, cid: String, this_hour: bool = false) -> float:
	var v: Variant = call_probe(&"charge_hours", [side, cid, this_hour])
	return float(v) if v != null else 0.0


## Runs one upkeep step for self-counter [param cid] on [param side].
func upkeep(side: int, cid: String) -> void:
	call_probe(&"upkeep", [side, cid])


## Transfers [param side]'s own debuff batches and statuses onto its foe at [param per] qi_max per stack.
func move_own_debuffs(side: int, per: float) -> void:
	call_probe(&"move_own_debuffs", [side, per])


## Returns the number of counted curses that [param holder] reads on [param target].
func counted_curses(holder: int, target: int) -> int:
	var v: Variant = call_probe(&"counted_curses", [holder, target])
	return int(v) if v != null else 0


## Fires Effect event [param ev_name] on [param side] with optional event payload [param ev].
func fire_event(side: int, ev_name: String, ev: Dictionary = {}) -> void:
	call_probe(&"fire_event", [side, ev_name, ev])


## Spends banked payloads held until [param ev_name] on [param side] with optional event payload [param ev].
func spend_banked(side: int, ev_name: String, ev: Dictionary = {}) -> void:
	call_probe(&"spend_banked", [side, ev_name, ev])


## Reads the live value of counter [param cid] on [param side].
func get_counter(side: int, cid: String) -> float:
	var v: Variant = call_probe(&"get_counter", [side, cid])
	return float(v) if v != null else 0.0


## Sets counter [param cid] on [param side] to [param value].
func set_counter(side: int, cid: String, value: float) -> void:
	call_probe(&"set_counter", [side, cid, value])


## Reads the expiry timestamps (ms) of charge counter [param cid] on [param side].
func get_counter_times(side: int, cid: String) -> PackedInt64Array:
	var v: Variant = call_probe(&"get_counter_times", [side, cid])
	return v as PackedInt64Array if v is PackedInt64Array else PackedInt64Array()


## Replaces the expiry timestamps (ms) of charge counter [param cid] on [param side].
## Accepts a [PackedInt64Array] or an [Array] of ints.
func set_counter_times(side: int, cid: String, times: Variant) -> void:
	var packed := PackedInt64Array()
	if times is PackedInt64Array:
		packed = times as PackedInt64Array
	elif times is Array:
		var arr: Array = times as Array
		packed.resize(arr.size())
		for i in arr.size():
			packed[i] = int(arr[i])
	call_probe(&"set_counter_times", [side, cid, packed])


## Returns [param side]'s fire log entries as an [Array] of [Dictionary] ([code]{t, art_id, group, tags}[/code]).
func get_fire_log(side: int) -> Array:
	var v: Variant = call_probe(&"get_fire_log", [side])
	return v as Array if v is Array else []


## Replaces [param side]'s fire log entries. Accepts [Dictionary] entries or GDScript [code][t, art_id, tags, group][/code] rows.
func set_fire_log(side: int, entries: Array) -> void:
	call_probe(&"set_fire_log", [side, entries])


## Returns [param side]'s live fight meters as a [Dictionary] of [code]{id: permille_int}[/code].
func get_meters(side: int) -> Dictionary:
	var v: Variant = call_probe(&"get_meters", [side])
	return v as Dictionary if v is Dictionary else {}


## Returns [param side]'s current stance ward bar value.
func get_sward(side: int) -> float:
	var v: Variant = call_probe(&"get_sward", [side])
	return float(v) if v != null else 0.0


## Returns [param side]'s current decoy count.
func get_decoys(side: int) -> int:
	var v: Variant = call_probe(&"get_decoys", [side])
	return int(v) if v != null else 0


## Returns [param side]'s active soul-reflect charge expiry timestamps (ms).
func get_soul_charges(side: int) -> PackedInt64Array:
	var v: Variant = call_probe(&"get_soul_charges", [side])
	return v as PackedInt64Array if v is PackedInt64Array else PackedInt64Array()


## Returns [param side]'s active curse-reflect charge expiry timestamps (ms).
func get_curse_charges(side: int) -> PackedInt64Array:
	var v: Variant = call_probe(&"get_curse_charges", [side])
	return v as PackedInt64Array if v is PackedInt64Array else PackedInt64Array()


## Returns [param side]'s active summons as an [Array] of [Dictionary].
func get_summons(side: int) -> Array:
	var v: Variant = call_probe(&"get_summons", [side])
	return v as Array if v is Array else []


## Returns [param side]'s active statuses keyed by status name.
func get_statuses(side: int) -> Dictionary:
	var v: Variant = call_probe(&"get_statuses", [side])
	return v as Dictionary if v is Dictionary else {}


## Returns [param side]'s live buff stack batches as an [Array] of [Dictionary].
func get_buffs(side: int) -> Array:
	var v: Variant = call_probe(&"get_buffs", [side])
	return v as Array if v is Array else []


## Returns [param side]'s live debuff stack batches as an [Array] of [Dictionary].
func get_debuffs(side: int) -> Array:
	var v: Variant = call_probe(&"get_debuffs", [side])
	return v as Array if v is Array else []


func _init_probe(probe_obj: Object, na: RefCounted, nb: RefCounted, nk: RefCounted, fight_seed: int,
		fixed_order: bool, norm_setup: Dictionary, log_enabled: bool) -> bool:
	for init_name in [&"create", &"setup", &"init_fight", &"init", &"start"]:
		if probe_obj.has_method(init_name):
			var ret: Variant = probe_obj.call(init_name, na, nb, nk, fight_seed, fixed_order, norm_setup, log_enabled)
			if ret is bool and not (ret as bool):
				var err: String = str(probe_obj.call(&"get_error")) if probe_obj.has_method(&"get_error") else ""
				_last_error = err if err != "" else ("FightProbe.%s returned false" % str(init_name))
				return false
			if ret is String and str(ret) != "":
				_last_error = str(ret)
				return false
			return true
	_last_error = "FightProbe exposes no recognized init method (create/setup/init_fight/init/start)"
	return false
