class_name FighterState
extends RefCounted
## One side's changing state during a [Fight] (ADR-0001): pools, timers and tallies, copied from its
## [FighterProfile] at the start. The profile is only read. No reference to the [Fight] or the other side
## (ADR-0001: no back-pointers; cyclic RefCounted references leak).
##
## Mirrors the sim's [code]Side[/code] (tools/design/combat_sim/engine.py). Slices 1-4a fields.
## A stack batch or status names its source by side index (0 = A, 1 = B), never by reference, so the two states
## never point at each other.


## A batch of element stacks: element, count, expiry ms (-1: the whole fight), source side and profile, length.
class StackBatch extends RefCounted:
	var el: String
	var n: float
	var until: int = -1
	var src_idx: int
	var src_p: FighterProfile
	var length: int = -1
	## A mark an Effect put on the batch ("rekindled": its expiry is not announced again); "" none.
	var mark: String = ""
	## Stack power, fixed at the grant: profiles never change in a fight, so this equals the sim's read-time value.
	var power: float = 1.0


## A status on this side: stacks, expiry ms (-1: until cleansed), source side, and the spec's extras.
class StatusState extends RefCounted:
	## Stacks may be fractional when an Effect grants them at a fractional scale, as in the sim.
	var stacks: float = 0.0
	var until: int = -1
	var src_idx: int
	var tag: String = ""
	var layer: int = 4
	var crossing: bool = false
	var no_lockout: bool = false
	## Laid while its caster held curse_fast >= 1 (Stage 6 b01; Sentence Stands): skips cleanses, expires on time only.
	var fast: bool = false
	## Internal Injury (not a catalogue status): damage stored, release period (s), next release (ms).
	var stored: float = 0.0
	var every: float = 3.0
	var next_release: int = 0
	## Drunk (stack_timers, 2026-11-26): each landing as [stacks, until ms]; empty for other statuses.
	var each: Array = []
	## Sleep (clock_stop): what its clock stop moved, [holder, key, new value], so an early wake gives the rest back.
	var clock: Array = []
	## First-applied timestamp (ms) and per-side sequence number for deterministic oldest-first cleanse ordering.
	var applied_ms: int = 0
	var seq: int = 0


## A cast talisman shield bar (kim_cuong): art id, remaining shield HP, expiry ms.
class TalShieldState extends RefCounted:
	var id: String = ""
	var left: float = 0.0
	var until: int = 0


## A ward shield bar in this fight: its definition, what is left, when it was last hit (ms), pieces left.
class ShieldState extends RefCounted:
	var def: WardShieldDef
	var left: float = 0.0
	var quiet_since: int = 0
	var pieces_left: int = 1


## An extra ward in this fight: up or down, cast window end and next cast (ms), its cast bar, the last hit that
## paid its per-hit fee.
class WardState extends RefCounted:
	var def: ExtraWardDef
	var up: bool = true
	var until: int = 0
	var ready: int = 0
	var bar: ShieldState = null
	var paid_hit: int = -1


## A timed mod from an Effect's mod action (the sim's temp_mods row): key, value, expiry ms, filter, Effect id.
class TempMod extends RefCounted:
	var key: String
	var v: float
	var until: int
	var filt: Dictionary
	var eid: String


## A held payload in the bank (Effects rule 16): its Effect, actions and banked scale.
class Banked extends RefCounted:
	var e: EffectDef
	var actions: Array[EffectDef.ActionDef]
	var n: float


## The compiled fighter (read only).
var p: FighterProfile
## "A" or "B", as in the sim's logs.
var label: String
## The realm's unit U and defence factor d_r.
var u: float
## The damage unit: u x the stage multiplier (Combat Formulas A); hits, ticks, trigger floors, heal arts.
var u_att: float
var g: float
var hp_max: float
var qi_base: float
var hp: float
var qi: float
## Per art, in slot order: next ready time (ms), charges left, firings.
var ready: PackedInt64Array = []
var charges: PackedInt32Array = []
var fired: PackedInt32Array = []
## Per art: the step a multi-step art tries next (0 = its first form).
var step: PackedInt32Array = []
## M1 Talismans (story-004): per-art remaining talisman stock (-1 = unlimited) and extra-fire tallies.
var art_stock: PackedInt32Array = []
var tal_extra_fired: PackedInt32Array = []
## Active cast talisman ward bars (kim_cuong).
var tal_shields: Array[TalShieldState] = []
## True when any slotted art carries a talisman cleanse share (prevents batch merging onto this side).
var has_talisman_cleanse: bool = false
## Monotonic per-side sequence counter for deterministic status tie-breaking.
var status_seq: int = 0
## Independent Phu Bao activation channel state (runs concurrently with ordinary arts, basics, wards, escape).
var pb_armed: bool = false
var pb_ready_cd_ms: int = 0
var pb_uses_left: int = 0
var pb_ready: int = -1
var pb_windup_until: int = -1
var pb_charges_used: int = 0
var pb_blood_hp_paid: float = 0.0
var pb_non_fire_reasons: Array[String] = []
var talisman_non_fire_reasons: Array[String] = []
## Next basic attack (ms) and next hit per companion (ms).
var basic_ready: int = 0
var comp_ready: PackedInt64Array = []
var down: bool = false
## The body shield bar, and the ward shield bars in order (the build's shields, then standing ward shields).
var body_bar: float = 0.0
var wshields: Array[ShieldState] = []
var xwards: Array[WardState] = []
## Element stacks on this side (buffs it gave itself, debuffs the foe gave it), statuses by id (insertion order,
## as the sim's dict), and the ms until each status may be reapplied.
var buffs: Array[StackBatch] = []
var debuffs: Array[StackBatch] = []
var statuses: Dictionary = {}
var lockouts: Dictionary = {}
## Second pools (Combat 11, R12): heart-demon points left and the share of divine sense spent; soul lockout ms.
var tam_ma: float = 0.0
var ts_spent: float = 0.0
var soul_ready: int = 0
## Tallies for the result.
var dealt: float = 0.0
var direct_dmg: float = 0.0
var spent: float = 0.0
var fat: float = 0.0
var healed: float = 0.0
var ward_paid: float = 0.0
## The last art's linh lực cost and health paid (a heal art refunds the former).
var last_cost: float = 0.0
var hp_paid: float = 0.0
## Effects (slice 4a): limits per Effect id ([fight, pulse, next ms, this firing], an Array changed in place), timed mods, the bank, self-counters (and the
## per-stack expiry times of counters with each_for), triggers this pulse and their damage, the stance ("" none),
## the arts fired in the last fire_log_ms ([t, art id, tags, group]), the event of the art being fired, the last
## art's slot.
var eff_state: Dictionary = {}
var temp_mods: Array[TempMod] = []
var banked: Array[Banked] = []
var counters: Dictionary = {}
## Kept counted chances, per mille (meter action; 2026-11-26): id -> value; reported at the fight's end.
var meters: Dictionary = {}
var counter_times: Dictionary = {}
## An extended last act running (Effects rule 11, 2026-11-26): the side is past its Down step, untargetable and
## inactive; only its window's free hits fire, a round each window_every ms, until window_until. Once a fight.
var window_on: bool = false
var window_until: int = 0
var window_next: int = 0
var window_every: int = 0
var window_spec: Dictionary = {}
var window_used: bool = false
## An escape channel open (Combat rule 10; one per side): the ms it ends (-1 none), its art's e_art; fled on success.
var channel_until: int = -1
var channel_e: float = 0.0
var fled: bool = false
## The prepared pill was burned (burn_pill; one a fight).
var pill_used: bool = false
## The duel readings (Combat rule 25, Formulas L; 2026-11-26): ms of the last damaging or movement art or evade,
## and of the last movement art or evade (-1: none yet); health fell to broken_threshold this fight; the ms the
## current stance began.
var t_act: int = -1
var t_move: int = -1
var crossed: bool = false
var state_since: int = 0
## Net losses per pulse for lost_last (2026-11-26): [ms, health lost, linh lực lost], the last lost_last_keep s; and
## health and linh lực at the last pulse's end (has_loss_prev false before the first pulse).
var loss_log: Array = []
var loss_prev_hp: float = 0.0
var loss_prev_qi: float = 0.0
var has_loss_prev: bool = false
var trig_count: int = 0
var trig_dmg: float = 0.0
var state: String = ""
var fire_log: Array = []
## Waiting next-art costs (2026-11-26; Nine Shao): [multiplier, filter]; the art that pays with one uses it.
var next_cost: Array = []
var nc_idx: int = -1
var cur_ev: Variant = null
var last_art: int = -1
## Slice 4b: delays this side took (ms, for the falloff), summons ([c, dtype, cd ms, next ms, until ms]), the
## elements whose own debuff batches a cleanse skips ({for_first, swap_buff}), refusals of Down left.
var delays: Array = []
var summons: Array = []
var protect: Dictionary = {}
var refusals_left: int = 1
## Đạo Đồ Effects (2026-11-20): when a hit last landed on this side (ms; own.since_hit), whether reflect_first is
## spent, the counted-crit meter (per mille), and the summed scale each Effect has given this pulse (scale_per_pulse).
var last_hit_t: int = 0
var reflected: bool = false
## The stance ward's points left and its highest this fight (Effects rule 6, Grow a ward; world-depth 2026-11-26).
var sward: float = 0.0
var sward_peak: float = 0.0
## Reflect a soul art: each charge's end in ms (SOUL_CHARGE_FIGHT for the whole fight).
var soul_charges: Array[int] = []
## Reflect a curse: each charge's end in ms (SOUL_CHARGE_FIGHT for the whole fight; A Fair Copy).
var curse_charges: Array[int] = []
const SOUL_CHARGE_FIGHT := 1 << 62
## Decoys held and hits avoided this pulse (Effects rule 6, Avoid a hit; Combat R6, avoid_budget).
var decoys: int = 0
var avoided: int = 0
var crit_meter: int = 0
var eff_pulse_n: Dictionary = {}
## True while stack_more is being read (bsum then ignores stack_more, so its conditions see the stacks without it).
var in_more: bool = false
## True when an always-on Effect carries stack_more: buff sums are then read live, never cached.
var more_live: bool = false
## The fight this side is in, weakly held (stack_more reads Effect mods); set by [Fight] only when [member more_live].
var fight_ref: WeakRef = null

var _reserve_keep: float
var _k: CombatConstants
## Sums of buff and debuff stats by key, valid until the stacks change ([method touch_buffs], [method touch_debuffs]).
var _bcache: Dictionary = {}
var _dcache: Dictionary = {}
## The profile's always-on mod entries per stat key, split once a fight for [method EffectRunner.mod] (perf only).
var mod_splits: Dictionary = {}


## One stat key's always-on mod entries, split for [method EffectRunner.mod] (a speed-up; the sums are unchanged):
## the leading entries with no conditions and no scale add the same in the same order whenever the context's filter
## fields are the same, so their partial sum is kept per context signature; the entries from the first with
## conditions or a scale on are read live, in order, as before.
class ModSplit extends RefCounted:
	## The leading fixed entries ([EffectDef, value, filter], as in always_by_key).
	var fixed: Array = []
	## The context fields the fixed entries' filters read (the sim's match()), in a set order.
	var fields: PackedStringArray = []
	## The entries after them, read live.
	var rest: Array = []
	## The fixed entries' sum per context: a tree keyed by each field's value ([method EffectRunner._fixed_sum]), and
	## per [method EffectRunner._ctx_sig] signature for contexts with other value types.
	var tree: Dictionary = {}
	var sums: Dictionary = {}
	## The same sum for no context (null_sum, once null_set).
	var null_sum: float = 0.0
	var null_set: bool = false


## The split of stat [param key]'s always-on mod entries, built on first use ([param always]: the profile's entries
## for it, not empty). The profile is never changed in a fight, so the split holds for the whole fight.
func mod_split(key: String, always: Array) -> ModSplit:
	var sp: ModSplit = mod_splits.get(key)
	if sp != null:
		return sp
	sp = ModSplit.new()
	var fixed_run := true
	var seen := {}
	for entry in always:
		var e: EffectDef = entry[0]
		if fixed_run and e.conds.is_empty() and e.scale == null:
			sp.fixed.append(entry)
			for fk in (entry[2] as Dictionary):
				for fld in EffectRunner.filter_fields(str(fk)):
					if not seen.has(fld):
						seen[fld] = true
						sp.fields.append(fld)
		else:
			fixed_run = false
			sp.rest.append(entry)
	mod_splits[key] = sp
	return sp


## The stat keys [method static_mods] holds, in its order (SM_* index into it).
const STATIC_KEYS: PackedStringArray = ["ward_pct", "resist", "block", "tick_block", "no_block", "no_body_shield",
		"pen", "ward_bill", "ignore_block", "pierce"]
const SM_WARD_PCT := 0
const SM_RESIST := 1
const SM_BLOCK := 2
const SM_TICK_BLOCK := 3
const SM_NO_BLOCK := 4
const SM_NO_BODY_SHIELD := 5
const SM_PEN := 6
const SM_WARD_BILL := 7
const SM_IGNORE_BLOCK := 8
const SM_PIERCE := 9
## STATIC_KEYS' index per key.
const _SM_INDEX := {"ward_pct": 0, "resist": 1, "block": 2, "tick_block": 3, "no_block": 4, "no_body_shield": 5,
		"pen": 6, "ward_bill": 7, "ignore_block": 8, "pierce": 9}
## The defender's and the attacker's STATIC_KEYS in the defence path, and the pulse's (bits by SM_* index).
const SM_DFN_BITS := (1 << SM_WARD_PCT) | (1 << SM_RESIST) | (1 << SM_BLOCK) | (1 << SM_TICK_BLOCK) \
		| (1 << SM_NO_BLOCK) | (1 << SM_NO_BODY_SHIELD)
const SM_ATT_BITS := (1 << SM_PEN) | (1 << SM_WARD_BILL) | (1 << SM_IGNORE_BLOCK)
const SM_PIERCE_BIT := 1 << SM_PIERCE
## The always-on part of [method static_mods] per damage type.
var _static_mods: Dictionary = {}
## Bumped whenever a live mod source changes (timed mods, banked payloads or their scale, the stance): the places that
## change them in [EffectRunner] and [Fight] add 1. [method live_key] keeps its key set while it stands.
var mods_ver: int = 0
var _live_keys: Dictionary = {}
var _live_keys_ver: int = -1


## Whether a live mod source (a timed mod, the stance's mods, a banked payload's mod action) names stat [param key].
## A superset test (it ignores filters and timed mods' ends): false means [method EffectRunner.mod] adds nothing from
## them for [param key]. Kept per [member mods_ver] (perf only).
func live_key(key: String) -> bool:
	if _live_keys_ver != mods_ver:
		_live_keys.clear()
		_live_keys_ver = mods_ver
		for tm in temp_mods:
			_live_keys[tm.key] = true
		if state != "":
			for kk in p.states.get(state, EffectRunner._NONE_D).get("mods", EffectRunner._NONE_D):
				_live_keys[str(kk)] = true
		for x in banked:
			for ac in x.actions:
				if ac.verb == "mod" and ac.arg is Dictionary:
					for kk in (ac.arg as Dictionary):
						_live_keys[str(kk)] = true
	return _live_keys.has(key)
## Bits (by SM_* index) of the STATIC_KEYS with an always-on entry that has conditions or a scale: [method static_mods]
## holds no value for them (callers read [method Fight.m]); -1 until the first [method static_mods].
var static_rest: int = -1


## This side's Effect mods for the defence path's and the pulse's plain reads, for damage type [param sdt]
## (STATIC_KEYS order): resist and pen read with the context {"dtype": sdt}, the others with none; each is the very
## float [method Fight.m] returns now (perf only), except for the keys in [member static_rest] (an always-on entry with
## conditions or a scale), whose slots hold 0 and which callers read with [method Fight.m]. The always-on part depends
## on the profile alone and is kept for the fight; timed mods, a stance's mods and banked payloads are then added key
## by key in the order [method EffectRunner.mod] adds them.
func static_mods(f: Fight, sdt: String) -> PackedFloat64Array:
	var base: Variant = _static_mods.get(sdt)
	if base == null:
		if static_rest < 0:
			static_rest = 0
			for i in STATIC_KEYS.size():
				var always: Array = p.always_by_key.get(STATIC_KEYS[i], EffectRunner._NONE_A)
				if not always.is_empty() and not mod_split(STATIC_KEYS[i], always).rest.is_empty():
					static_rest |= 1 << i
		var dctx0: Dictionary = {"dtype": sdt}
		var fixed := PackedFloat64Array()
		for i in STATIC_KEYS.size():
			var always: Array = p.always_by_key.get(STATIC_KEYS[i], EffectRunner._NONE_A)
			# EffectRunner.mod's sum before its live sources: the fixed entries, else 0 (no value for a rest key)
			fixed.append(EffectRunner._fixed_sum(f, mod_split(STATIC_KEYS[i], always),
					dctx0 if (i == SM_RESIST or i == SM_PEN) else null) if (not always.is_empty() and (static_rest & (1 << i)) == 0) else 0.0)
		_static_mods[sdt] = fixed
		base = fixed
	if temp_mods.is_empty() and banked.is_empty() and state == "":
		return base
	var out: PackedFloat64Array = (base as PackedFloat64Array).duplicate()
	var dctx: Dictionary = {"dtype": sdt}
	for tm in temp_mods:
		var ti: int = _SM_INDEX.get(tm.key, -1)
		if ti >= 0 and tm.until > f.t and EffectRunner.matches(f, tm.filt, dctx if (ti == SM_RESIST or ti == SM_PEN) else null):
			out[ti] += tm.v
	if state != "":
		var st_mods: Dictionary = p.states.get(state, EffectRunner._NONE_D).get("mods", EffectRunner._NONE_D)
		if not st_mods.is_empty():
			for si in STATIC_KEYS.size():
				if st_mods.has(STATIC_KEYS[si]):
					out[si] += float(st_mods[STATIC_KEYS[si]])
	for x in banked:
		for ac in x.actions:
			if ac.verb != "mod":
				continue
			var arg: Dictionary = ac.arg
			for bi in STATIC_KEYS.size():
				if arg.has(STATIC_KEYS[bi]) and EffectRunner.matches(f, arg, dctx if (bi == SM_RESIST or bi == SM_PEN) else null):
					out[bi] += float(arg[STATIC_KEYS[bi]]) * x.n
	return out


## Sets up the side as the sim's Side does: full health, linh lực less the reserved share.
func _init(profile: FighterProfile, side_label: String, k: CombatConstants) -> void:
	p = profile
	label = side_label
	_k = k
	tam_ma = p.tam_ma
	u = k.u[p.realm]
	u_att = u * p.stage_mult
	g = k.realm_def[p.realm]
	hp_max = k.health_units * u * p.n_body * k.health_mult * g
	qi_base = k.qi_units * u * p.n_qi
	_reserve_keep = 1.0 - minf(k.reserve_cap, p.reserved)
	hp = hp_max
	qi = qi_base * _reserve_keep
	var n: int = p.arts.size()
	ready.resize(n)
	charges.resize(n)
	fired.resize(n)
	step.resize(n)
	art_stock.resize(n)
	tal_extra_fired.resize(n)
	for i in n:
		charges[i] = p.arts[i].charges
		art_stock[i] = p.arts[i].talisman_stock
		if p.arts[i].talisman_cleanse_share > 0.0:
			has_talisman_cleanse = true
	if not p.phu_bao.is_empty():
		pb_armed = bool(p.phu_bao.get("armed", false))
		pb_ready_cd_ms = int(p.phu_bao.get("ready_cd_ms", CombatConstants.ms(float(p.phu_bao.get("ready_cd", 2.5)))))
		pb_uses_left = int(p.phu_bao.get("uses_per_fight", 1)) if pb_armed else 0
		pb_ready = pb_ready_cd_ms if (pb_armed and pb_uses_left > 0) else -1
		if not pb_armed:
			var rsn: String = str(p.phu_bao.get("unarmed_reason", "Safety Latch SAFE"))
			pb_non_fire_reasons.append(rsn)
			talisman_non_fire_reasons.append(rsn)
	comp_ready.resize(p.companions.size())
	state = p.state_start
	refusals_left = p.refusals
	more_live = p.always_by_key.has("stack_more")
	for mid in p.meters:
		meters[mid] = int(floorf(float(p.meters[mid].get("start", 0.0)) * 1000.0 + 0.5))
	for cid in p.counter_def:
		counters[cid] = 0.0
		counter_times[cid] = []
	body_bar = p.body_shield * hp_max
	for sd in p.shields:
		var sh := ShieldState.new()
		sh.def = sd
		sh.left = sd.size * qi_base * (1.0 if sd.pieces != 0 else 0.0)
		sh.pieces_left = sd.pieces
		wshields.append(sh)
	for wd in p.wards:
		var ws := WardState.new()
		ws.def = wd
		ws.up = wd.model != ExtraWardDef.Model.CAST
		xwards.append(ws)
		if wd.shield != 0.0 and wd.model != ExtraWardDef.Model.CAST:
			# a standing ward's shield joins the ward shields
			var bar_def := WardShieldDef.new()
			bar_def.size = wd.shield
			var bar := ShieldState.new()
			bar.def = bar_def
			bar.left = wd.shield * qi_base
			wshields.append(bar)


## Maximum linh lực: qi_base, raised by Water buff stacks.
func qi_max() -> float:
	return qi_base * (1.0 + bsum("qi_max"))


## Stacks of status [param sid] on this side (0 when absent).
func st(sid: String) -> float:
	if statuses.is_empty():
		return 0.0
	var s: StatusState = statuses.get(sid)
	return s.stacks if s != null else 0.0


## The sum of [param key] over this side's buff stacks, each at its own power (the sim's bsum).
func bsum(key: String) -> float:
	if buffs.is_empty():
		return 0.0
	if more_live:
		return _bsum_live(key)
	var hit: Variant = _bcache.get(key)
	if hit != null:
		return hit
	var tot: float = 0.0
	var alias: Dictionary = p.stack_alias
	for x in buffs:
		var tab: Dictionary = _k.buff.get(x.el, EffectRunner._NONE_D)
		tot += float(tab.get(key, 0.0)) * x.n * x.power
		if not alias.is_empty() and alias.has(x.el):   # stacks of this element also count as the listed ones
			for el2 in alias[x.el]:
				var tab2: Dictionary = _k.buff.get(el2, EffectRunner._NONE_D)
				tot += float(tab2.get(key, 0.0)) * x.n * x.power
	_bcache[key] = tot
	return tot


## bsum with stack_more read live (Rising Tide): each batch's stat is scaled by 1 + stack_more for its element, whose
## conditions read the stacks without stack_more (the [member in_more] guard). Never cached: its inputs change by the
## moment.
func _bsum_live(key: String) -> float:
	var f: Fight = fight_ref.get_ref() if fight_ref != null else null
	var use_more: bool = f != null and not in_more
	var tot: float = 0.0
	var alias: Dictionary = p.stack_alias
	# stack_more per element, read once a call: nothing changes while the sum is read, so each read of an element would
	# give the same value (perf only)
	var more_of: Dictionary = {}
	for x in buffs:
		var more: float = 1.0
		if use_more:
			var got: Variant = more_of.get(x.el)
			if got != null:
				more = got
			else:
				in_more = true
				var mctx: Dictionary = {"element": x.el, "kind": "buff"}
				more = maxf(0.0, 1.0 + f.m(self, "stack_more", mctx))
				in_more = false
				more_of[x.el] = more
		var tab: Dictionary = _k.buff.get(x.el, EffectRunner._NONE_D)
		tot += float(tab.get(key, 0.0)) * x.n * x.power * more
		if not alias.is_empty() and alias.has(x.el):
			for el2 in alias[x.el]:
				var tab2: Dictionary = _k.buff.get(el2, EffectRunner._NONE_D)
				tot += float(tab2.get(key, 0.0)) * x.n * x.power * more
	return tot


## The sum of [param key] over the debuff stacks on this side, each at its source's power (the sim's dsum).
func dsum(key: String) -> float:
	if debuffs.is_empty():
		return 0.0
	var hit: Variant = _dcache.get(key)
	if hit != null:
		return hit
	var tot: float = 0.0
	for x in debuffs:
		var tab: Dictionary = _k.debuff.get(x.el, EffectRunner._NONE_D)
		tot += float(tab.get(key, 0.0)) * x.n * x.power
	_dcache[key] = tot
	return tot


## Call after any change to [member buffs] (a grant, an expiry): the cached sums are dropped.
func touch_buffs() -> void:
	_bcache.clear()


## Appends [param x] to [member buffs] and brings the cached sums up to date. A sum is a fold over the batches in
## list order, so the new batch's terms added to a cached sum, in the order [method bsum] adds them, give the very
## float a full recount would (the cache stays bit-identical; perf only).
func add_buff(x: StackBatch) -> void:
	buffs.append(x)
	if _bcache.is_empty():
		return
	if more_live or buffs.size() == 1:   # never cached live; a first batch: the cache held nothing valid
		_bcache.clear()
		return
	var tab: Dictionary = _k.buff.get(x.el, EffectRunner._NONE_D)
	var alias: Dictionary = p.stack_alias
	var al: Array = alias[x.el] if (not alias.is_empty() and alias.has(x.el)) else EffectRunner._NONE_A
	for key in _bcache:
		var tot: float = _bcache[key]
		tot += float(tab.get(key, 0.0)) * x.n * x.power
		for el2 in al:
			var tab2: Dictionary = _k.buff.get(el2, EffectRunner._NONE_D)
			tot += float(tab2.get(key, 0.0)) * x.n * x.power
		_bcache[key] = tot


## Appends [param x] to [member debuffs] and brings the cached sums up to date, as [method add_buff].
func add_debuff(x: StackBatch) -> void:
	debuffs.append(x)
	if _dcache.is_empty():
		return
	if debuffs.size() == 1:
		_dcache.clear()
		return
	var tab: Dictionary = _k.debuff.get(x.el, EffectRunner._NONE_D)
	for key in _dcache:
		var tot: float = _dcache[key]
		tot += float(tab.get(key, 0.0)) * x.n * x.power
		_dcache[key] = tot


## Call after any change to [member debuffs] (a grant, an expiry, a cleanse): the cached sums are dropped.
func touch_debuffs() -> void:
	_dcache.clear()


## Usable linh lực: the maximum less what reservations hold (Combat Defence & Healing rule 10).
func qi_use() -> float:
	return qi_max() * _reserve_keep
