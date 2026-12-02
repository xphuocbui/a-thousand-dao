class_name CombatConstants
extends RefCounted
## The fight engine's constants (ADR-0001), loaded from [code]assets/data/combat_engine.json[/code], the one source
## the Python design sim ([code]tools/design/combat_sim/engine.py[/code]) reads too. Values are in seconds as in the
## file; the [code]*_ms[/code] fields are the engine's integer-millisecond forms, rounded as the sim's [code]ms()[/code].
##
## Usage:
## [codeblock]
## var k := CombatConstants.from_game_data(gd)
## if not k.errors.is_empty():
##     push_error("\n".join(k.errors))
## [/codeblock]

## Damage types and elements the engine knows (the sim's DTYPES and ELEMENTS).
const DTYPES := ["phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light"]
const ELEMENTS := ["", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"]
## ELEMENTS as a set, for membership tests in hot paths (the same members).
const ELEMENT_SET := {"": true, "fire": true, "water": true, "earth": true, "metal": true, "wood": true, "ice": true,
		"thunder": true, "wind": true, "light": true, "dark": true}
## Where the game keeps the constants.
const DEFAULT_PATH := "res://assets/data/combat_engine.json"
## The K keys this engine slice reads; a missing one stops the load.
const REQUIRED_K := [
	"fatigue_start", "fatigue_units", "fatigue_pow", "time_limit", "realm_def", "fatigue_by_realm", "health_mult",
	"regen_base", "regen_k", "cost_scale", "drain_scale", "cooldown_min", "basic_cooldown", "pulse", "bypass_cap",
	"pierce_cap", "health_units", "qi_units", "cost_red_cap", "reserve_cap", "pay_keep_health", "min_hit",
	"crit_cap", "evade_cap", "recharge_delay", "shield_recharge",
	"min_batch", "curse_slots", "curse_duration_max", "slowed_time_pct", "soul_beta", "rho_min", "soul_cap",
	"soul_lockout", "curse_heal_taken_max", "status_chance_min", "status_chance_max", "purity_stack_power",
	"water_ice_share", "cleanse_min_stacks", "trig_cap", "trig_depth", "trig_budget", "trig_floor_u", "layer_caps",
	"l1_soft", "delay_window", "delay_falloff", "summon_c", "summon_for", "injury_every", "refuse_down_health",
	"escape_channel", "escape_realm_step", "escape_lock_penalty", "escape_min", "escape_max",
	"fight_hour", "lost_last_keep", "composed_after", "pressing_after", "act_window", "broken_threshold",
]

var fatigue_start: float
var fatigue_units: float
var fatigue_pow: float
var time_limit: float
## Realm defence factor d_r per realm (Combat Formulas A, Combat Defence C).
var realm_def: PackedFloat64Array
var fatigue_by_realm: bool
var health_mult: float
var regen_base: float
var regen_k: float
var cost_scale: float
var drain_scale: float
var cooldown_min: float
var basic_cooldown: float
var pulse: float
var bypass_cap: float
## Hits a side's decoys may avoid per pulse (Combat R6; decoys, Effects rule 6, 2026-11-26).
var avoid_budget: float
var pierce_cap: float
## health_max = health_units x U x n_body x health_mult x d_r; qi_base = qi_units x U x n_qi.
var health_units: float
var qi_units: float
## Caps on the cost-reduction and reserved shares.
var cost_red_cap: float
var reserve_cap: float
## An art paid in health must leave at least this much health.
var pay_keep_health: float
## A hit that reaches health removes at least this much (ticks excepted).
var min_hit: float
## Caps on crit and evade chance (shares); a standing shield refills shield_recharge of its bar per pulse after
## recharge_delay seconds without a hit.
var crit_cap: float
var evade_cap: float
var recharge_delay: float
var shield_recharge: float
## Element stacks and statuses (Effects rule 9a, Status Catalogue; Combat Formulas F, R22): the shortest batch
## (s), curse slots, the curse duration clamp (pulses), Slowed Time's slow per stack, the status chance clamp,
## purity's stack power and the Water/Ice share.
var min_batch: float
var curse_slots: int
var curse_duration_max: float
var slowed_time_pct: float
var status_chance_min: float
var status_chance_max: float
var purity_stack_power: float
var water_ice_share: float
## A debuff batch below this many stacks after the cleansing ward's share is gone.
var cleanse_min_stacks: float
## Triggers (Combat Formulas G): firings per side per pulse, the depth of events Effects may raise, the trigger
## damage budget and its floor in U. Damage layers (Combat Formulas A): caps per layer x1..x5, and x1's soft cap
## (threshold, share kept above it).
var trig_cap: int
var trig_depth: int
var trig_budget: float
var trig_floor_u: float
var layer_caps: PackedFloat64Array
var l1_soft: PackedFloat64Array
## Timers (R1): a delay's falloff per delay taken within delay_window seconds. Summons' default coefficient and
## seconds; Internal Injury's default release period (s); the health a refused Down leaves (Effects rule 11).
var delay_window: float
var delay_window_ms: int
var delay_falloff: float
var summon_c: float
var summon_for: float
var injury_every: float
var refuse_down_health: float
## Escape (Combat rule 10, Formulas I; world-depth Stage 5): the channel (ms), the realm and lock terms, the clamp.
var escape_channel_ms: int
var escape_realm_step: float
var escape_lock_penalty: float
var escape_min: float
var escape_max: float
## R3/R25: body shield absorption caps for Chaos (0.50) and Soul (0.30).
var stops_cap_chaos: float = 0.5
var stops_cap_soul: float = 0.3
## Slice 3: a fight hour (ms) for charge hours; how long the lost_last record keeps (ms).
var fight_hour_ms: int
var lost_last_keep_ms: int
## Slice 5, the duel readings (Combat Formulas L): ms, and the Broken / Wounded health share.
var composed_after_ms: int
var pressing_after_ms: int
var act_window_ms: int
var broken_threshold: float
## The Effect vocabulary (Effects GDD rules 5-6) and an "elem" art's usual damage type by element.
var events: Array = []
## Effects GDD words for engine events, read through at load (world-depth Stage 5): {word: engine event}.
var event_alias: Dictionary = {}
## REQUEST_TAGS: the request tags a fight keeps (tribulation); the rest are ignored (2026-11-26).
var request_tags: Array = []
var mod_keys: Array = []
var actions: Array = []
var elem_type: Dictionary = {}
## Track C R8: pre-fight preparation choice catalog {source_id: {situations, ...}}.
var prep_choices: Dictionary = {}
## Track C R9: carried-ground share by situation [foreseen, ambush, blind].
var carried_ground_shares: PackedFloat64Array = PackedFloat64Array([1.0, 0.7, 0.5])
## Track C R37: Body-as-L3 floor points by realm 0..4 (Thể Đạo Body Is the Treasure).
var body_as_l3_pts: PackedFloat64Array = PackedFloat64Array([35.0, 50.0, 70.0, 95.0, 125.0])
## Soul attacks (Combat 24, E2): the exponent on rho, the rho floor, the cap per hit, the lockout (s); and the
## curse bounds and companion cap (Combat Defence & Healing E, Combat J, Effects Status Catalogue).
var soul_beta: float
var rho_min: float
var soul_cap: float
var soul_lockout: float
var curse_heal_taken_max: float
var curse_cost_raise_max: float = 0.5
var curse_drain_raise_max: float = 0.5
var c_comp_cap: float = 1.0
## Tables: per element, the stat each buff or debuff stack adds; the Status Catalogue by id; an element
## debuff's tick type. Keys are Strings, as in the file.
var buff: Dictionary = {}
var debuff: Dictionary = {}
var status: Dictionary = {}
var tick_type: Dictionary = {}
## The curse numbers the hot path reads, copied from the Status Catalogue at load (typed, no lookups per hit).
var sundered_res_pts: float
var exposed_res_all: float
var leaking_bill_up: float
var heavy_cost_up: float
var stagnation_dampen: float
var withering_heal_taken: float
var slackened_soul_res: float
var slowed_cap: int
## The per-realm unit U.
var u: PackedFloat64Array
## Realm suppression by realm gap (Combat Formulas H).
var supp: PackedFloat64Array
## Block points to health, per realm.
var block_unit: PackedFloat64Array
## Base lifespan (years) per realm, loaded from cultivation_realms.json (ADR-0013, AC-EF-39).
var realm_lifespan: PackedFloat64Array = []

var pulse_ms: int
var time_limit_ms: int
var fatigue_start_ms: int
var cooldown_min_ms: int
var recharge_delay_ms: int
var soul_lockout_ms: int

## Load problems; empty when the constants are usable.
var errors: PackedStringArray = []

## Thread-safe weak cache of parsed [CombatConstants] per [GameData] instance.
static var _cache_mutex: Mutex = Mutex.new()
static var _cache: Dictionary = {}
const _MAX_CACHE_ENTRIES: int = 64


## Clears cached [CombatConstants] entries (primarily for test isolation).
static func clear_cache() -> void:
	_cache_mutex.lock()
	_cache.clear()
	_cache_mutex.unlock()


## Seconds to whole milliseconds, exactly as the sim's [code]ms()[/code]: floor(sec x 1000 + 0.5).
static func ms(sec: float) -> int:
	return floori(sec * 1000.0 + 0.5)


## @deprecated Use [method from_game_data] instead (ADR-0012 single-reader rule).
## Delegates through [DataRegistry] for legacy test callers until migrated off [method load_file].
static func load_file(path: String = DEFAULT_PATH) -> CombatConstants:
	var reg := DataRegistry.new()
	var parsed: Variant = reg.load_json_file(path)
	if not reg.errors.is_empty():
		var k := CombatConstants.new()
		k.errors.append_array(reg.errors)
		return k
	if not (parsed is Dictionary):
		var bad := CombatConstants.new()
		bad.errors.append("%s: not a JSON object" % path)
		return bad
	return from_dict(parsed)


## The constants from the game's loaded data (Config owns every data read; ADR-0012, architecture.md Data Flow 4).
## Cached weakly per [GameData] instance (validated by [WeakRef] and source dict identity, guarded by [Mutex]).
## Check [member errors] before use.
static func from_game_data(gd: GameData) -> CombatConstants:
	if gd == null:
		var nil_k := CombatConstants.new()
		nil_k.errors.append("combat_engine.json: GameData is null")
		return nil_k
	var d: Dictionary = gd.file("combat_engine")
	if d.is_empty():
		var k := CombatConstants.new()
		k.errors.append("combat_engine.json is not in the game data")
		return k
	var gid: int = gd.get_instance_id()
	_cache_mutex.lock()
	var entry: Variant = _cache.get(gid, null)
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if is_same(instance_from_id(gid), gd) and is_same(ed.get("src", null), d):
			var cached_k: CombatConstants = ed["val"] as CombatConstants
			_cache_mutex.unlock()
			return cached_k
	_cache_mutex.unlock()
	var built: CombatConstants = from_dict(d)
	if built.errors.is_empty():
		if gd.registry != null and gd.registry.has_file("cultivation_realms"):
			var rl := PackedFloat64Array()
			for r_rec in gd.realms():
				if r_rec is Dictionary:
					rl.append(float((r_rec as Dictionary).get("lifespan", 0.0)))
			built.realm_lifespan = rl
		_cache_mutex.lock()
		if _cache.size() >= _MAX_CACHE_ENTRIES:
			var dead_ids: Array = []
			for cid in _cache:
				if not is_instance_id_valid(int(cid)):
					dead_ids.append(cid)
			for cid in dead_ids:
				_cache.erase(cid)
			if _cache.size() >= _MAX_CACHE_ENTRIES:
				_cache.clear()
		_cache[gid] = {"src": d, "val": built}
		_cache_mutex.unlock()
	return built


## Builds the constants from the parsed file. Check [member errors] before use.
static func from_dict(d: Dictionary) -> CombatConstants:
	var k := CombatConstants.new()
	var kd: Dictionary = d.get("K", {})
	for key in REQUIRED_K:
		if not kd.has(key):
			k.errors.append("combat_engine.json: K.%s is missing" % key)
	for key in ["BUFF", "DEBUFF", "STATUS", "TICK_TYPE"]:
		if not (d.get(key) is Dictionary):
			k.errors.append("combat_engine.json: %s is missing" % key)
	for key in ["U", "SUPP", "BLOCK_UNIT"]:
		if not (d.get(key) is Array) or (d[key] as Array).size() != 5:
			k.errors.append("combat_engine.json: %s must list 5 realms" % key)
	if not k.errors.is_empty():
		return k
	k.fatigue_start = float(kd.fatigue_start)
	k.fatigue_units = float(kd.fatigue_units)
	k.fatigue_pow = float(kd.fatigue_pow)
	k.time_limit = float(kd.time_limit)
	k.realm_def = PackedFloat64Array(kd.realm_def)
	k.fatigue_by_realm = bool(kd.fatigue_by_realm)
	k.health_mult = float(kd.health_mult)
	k.regen_base = float(kd.regen_base)
	k.regen_k = float(kd.regen_k)
	k.cost_scale = float(kd.cost_scale)
	k.drain_scale = float(kd.drain_scale)
	k.cooldown_min = float(kd.cooldown_min)
	k.basic_cooldown = float(kd.basic_cooldown)
	k.pulse = float(kd.pulse)
	k.bypass_cap = float(kd.bypass_cap)
	k.avoid_budget = float(kd.avoid_budget)
	k.pierce_cap = float(kd.pierce_cap)
	k.health_units = float(kd.health_units)
	k.qi_units = float(kd.qi_units)
	k.cost_red_cap = float(kd.cost_red_cap)
	k.reserve_cap = float(kd.reserve_cap)
	k.pay_keep_health = float(kd.pay_keep_health)
	k.min_hit = float(kd.min_hit)
	k.crit_cap = float(kd.crit_cap)
	k.evade_cap = float(kd.evade_cap)
	k.recharge_delay = float(kd.recharge_delay)
	k.shield_recharge = float(kd.shield_recharge)
	k.min_batch = float(kd.min_batch)
	k.curse_slots = int(kd.curse_slots)
	k.curse_duration_max = float(kd.curse_duration_max)
	k.slowed_time_pct = float(kd.slowed_time_pct)
	k.status_chance_min = float(kd.status_chance_min)
	k.status_chance_max = float(kd.status_chance_max)
	k.purity_stack_power = float(kd.purity_stack_power)
	k.water_ice_share = float(kd.water_ice_share)
	k.cleanse_min_stacks = float(kd.cleanse_min_stacks)
	k.trig_cap = int(kd.trig_cap)
	k.trig_depth = int(kd.trig_depth)
	k.trig_budget = float(kd.trig_budget)
	k.trig_floor_u = float(kd.trig_floor_u)
	k.layer_caps = PackedFloat64Array(kd.layer_caps)
	k.l1_soft = PackedFloat64Array(kd.l1_soft)
	k.delay_window = float(kd.delay_window)
	k.delay_window_ms = ms(k.delay_window)
	k.delay_falloff = float(kd.delay_falloff)
	k.summon_c = float(kd.summon_c)
	k.summon_for = float(kd.summon_for)
	k.injury_every = float(kd.injury_every)
	k.refuse_down_health = float(kd.refuse_down_health)
	k.escape_channel_ms = ms(float(kd.escape_channel))
	k.escape_realm_step = float(kd.escape_realm_step)
	k.escape_lock_penalty = float(kd.escape_lock_penalty)
	k.escape_min = float(kd.escape_min)
	k.escape_max = float(kd.escape_max)
	k.stops_cap_chaos = float(kd.get("stops_cap_chaos", 0.5))
	k.stops_cap_soul = float(kd.get("stops_cap_soul", 0.3))
	k.fight_hour_ms = ms(float(kd.fight_hour))
	k.lost_last_keep_ms = ms(float(kd.lost_last_keep))
	k.composed_after_ms = ms(float(kd.composed_after))
	k.pressing_after_ms = ms(float(kd.pressing_after))
	k.act_window_ms = ms(float(kd.act_window))
	k.broken_threshold = float(kd.broken_threshold)
	k.events = d.get("EVENTS", [])
	k.event_alias = d.get("EVENT_ALIAS", {})
	k.request_tags = d.get("REQUEST_TAGS", [])
	k.mod_keys = d.get("MOD_KEYS", [])
	k.actions = d.get("ACTIONS", [])
	k.elem_type = d.get("ELEM_TYPE", {})
	k.prep_choices = d.get("PREP_CHOICES", {}) if d.get("PREP_CHOICES") is Dictionary else {}
	if kd.get("carried_ground_shares") is Array and (kd.get("carried_ground_shares") as Array).size() == 3:
		k.carried_ground_shares = PackedFloat64Array(kd.get("carried_ground_shares"))
	if kd.get("body_as_l3_pts") is Array and (kd.get("body_as_l3_pts") as Array).size() == 5:
		k.body_as_l3_pts = PackedFloat64Array(kd.get("body_as_l3_pts"))
	k.soul_beta = float(kd.soul_beta)
	k.rho_min = float(kd.rho_min)
	k.soul_cap = float(kd.soul_cap)
	k.soul_lockout = float(kd.soul_lockout)
	k.curse_heal_taken_max = float(kd.curse_heal_taken_max)
	k.curse_cost_raise_max = float(kd.get("curse_cost_raise_max", 0.5))
	k.curse_drain_raise_max = float(kd.get("curse_drain_raise_max", 0.5))
	k.c_comp_cap = float(kd.get("c_comp_cap", 1.0))
	k.buff = d.BUFF
	k.debuff = d.DEBUFF
	k.status = d.STATUS
	k.tick_type = d.TICK_TYPE
	for sid in ["sundered", "exposed", "leaking_ward", "heavy_breath", "stagnation", "withering", "slackened_soul", "slowed_time"]:
		if not k.status.has(sid):
			k.errors.append("combat_engine.json: STATUS.%s is missing" % sid)
			return k
	k.sundered_res_pts = float(k.status.sundered.res_pts)
	k.exposed_res_all = float(k.status.exposed.res_all)
	k.leaking_bill_up = float(k.status.leaking_ward.bill_up)
	k.heavy_cost_up = float(k.status.heavy_breath.cost_up)
	k.stagnation_dampen = float(k.status.stagnation.regen_dampen)
	k.withering_heal_taken = float(k.status.withering.heal_taken)
	k.slackened_soul_res = float(k.status.slackened_soul.soul_res)
	k.slowed_cap = int(k.status.slowed_time.cap)
	k.u = PackedFloat64Array(d.U)
	k.supp = PackedFloat64Array(d.SUPP)
	k.block_unit = PackedFloat64Array(d.BLOCK_UNIT)
	k.pulse_ms = ms(k.pulse)
	k.time_limit_ms = ms(k.time_limit)
	k.fatigue_start_ms = ms(k.fatigue_start)
	k.cooldown_min_ms = ms(k.cooldown_min)
	k.recharge_delay_ms = ms(k.recharge_delay)
	k.soul_lockout_ms = ms(k.soul_lockout)
	if k.realm_def.size() != 5:
		k.errors.append("combat_engine.json: K.realm_def must list 5 realms")
	return k
