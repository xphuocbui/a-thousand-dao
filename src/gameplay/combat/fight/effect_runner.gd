class_name EffectRunner
extends RefCounted
## The Effect interpreter (ADR-0001 decision 3; Effects GDD rules 5, 6, 8, 16), ported from the sim's
## [code]read[/code], [code]holds[/code], [code]scale[/code], [code]mod[/code], [code]fire_event[/code],
## [code]allowed[/code], [code]mark[/code], [code]bank[/code], [code]spend_banked[/code] and [code]do[/code] in the same
## order. Static functions that take the [Fight] as an argument, so neither holds the other (ADR-0001: no
## back-pointers). Events and contexts are Dictionaries with the sim's keys.


## A readable's value for side [param s] (Effects rule 5): own.* reads s, foe.* its foe; time and event.* read the
## clock and the event.
## Shared read-only empties, so a lookup's default allocates nothing (GDScript evaluates defaults eagerly, and an
## allocation takes an engine-wide lock that stops fights scaling across threads: ADR-0003 spike, 2026-11-14).
const _NONE_A: Array = []
const _NONE_D: Dictionary = {}
## The filter keys matched by equality (the sim's match()).
const _EQ_KEYS: Array = ["element", "kind", "status", "art_id", "source", "group"]   # group: 2026-11-26
## Each filter key's test in [method matches]: 1 tags, 2 not_tags, 3 not_art_id, 4 is_crit, 5 dtype, 6 equality
## (_EQ_KEYS); any other key is not a filter.
const _FILTER_KIND: Dictionary = {"tags": 1, "not_tags": 2, "not_art_id": 3, "is_crit": 4, "dtype": 5, "element": 6,
		"kind": 6, "status": 6, "art_id": 6, "source": 6, "group": 6}
## Hard stack-safety ceiling for pathological recursive event cycles (matches native C++ EffectRunner::MAX_EFFECT_DEPTH).
const MAX_EFFECT_DEPTH: int = 64

static func read(f: Fight, s: FighterState, r: EffectDef.ReadDef, ev: Variant) -> float:
	if r.side == 2:
		if r.key == "time":
			return f.t / 1000.0
		if r.key == "tag":   # a kept request tag (Combat rule 12, AC-CB-104)
			return 1.0 if f.tags.has(r.param) else 0.0
		if r.key == "cycle":   # the pulse index modulo n (Tide's 6-pulse cycle)
			@warning_ignore("integer_division")
			var pulse_index: int = f.t / f.k.pulse_ms
			return float(pulse_index % r.window_ms)
		var evd: Dictionary = ev if ev is Dictionary else {}
		var v: Variant = evd.get(r.param, 0.0)
		return float(v) if (v is float or v is int or v is bool) else 0.0
	var x: FighterState = s if r.side == 0 else f.foe_of(s)
	match r.key:
		"hp_share":
			return maxf(0.0, x.hp) / x.hp_max
		"hp_missing_share":
			return 1.0 - maxf(0.0, x.hp) / x.hp_max
		"qi_share":
			return x.qi / x.qi_max()
		"qi_missing_share":
			return 1.0 - x.qi / x.qi_max()
		"buff":
			return _count_buffs(x, r.param)
		"debuff":
			return _count(x.debuffs, r.param)
		"status":
			return x.st(r.param)
		"counter":
			var cdef: Dictionary = x.p.counter_def.get(r.param, _NONE_D)
			if cdef.get("each_for") != null and float(cdef.each_for) != 0.0:
				x.counter_times[r.param] = _live_times(x.counter_times[r.param], f.t)
				return float((x.counter_times[r.param] as Array).size())
			return float(x.counters.get(r.param, 0.0))
		"lost_last":
			return f.lost_last(x, r.param, r.window_ms)
		"composed", "composed_time", "pressing", "foe_pressed", "since_act", "field_up", "broken", "wounded":
			return f.reading(x, r.key)
		"counter_hours", "counter_this_hour":
			return f.charge_hours(x, r.param, r.key == "counter_this_hour")
		"distinct_statuses":
			var n: int = 0
			for sid in x.statuses:
				if x.statuses[sid].stacks > 0:
					n += 1
			var els := {}
			for d in x.debuffs:
				els[d.el] = true
			return float(n + els.size() + f.counted_curses(s, x))
		"fired":
			var tot: int = 0
			for v in x.fired:
				tot += v
			return float(tot)
		"curses":
			var c: int = 0
			for sid in x.statuses:
				if x.statuses[sid].stacks > 0 and str(f.k.status.get(sid, _NONE_D).get("kind", "")) == "curse":
					c += 1
			return float(c + f.counted_curses(s, x))
		"cleansable":
			return float(f.cleansable_count(x))
		"tech_layer":   # a technique's layer (2026-11-26; Move the Sickness)
			return float(x.p.tech_layers.get(r.param, 0))
		"ward_paid":
			return x.ward_paid / x.qi_max()
		"body_shield_share":
			return x.body_bar / x.hp_max
		"ward_share":   # the stance ward now and its peak, shares of maximum health (W1, 2026-11-26)
			return x.sward / x.hp_max
		"ward_peak":
			return x.sward_peak / x.hp_max
		"ward_of_peak":   # the stance ward as a share of its peak (0 with no peak)
			return x.sward / x.sward_peak if x.sward_peak > 0.0 else 0.0
		"boss":
			return 1.0 if x.p.boss else 0.0
		"tam_ma":
			return x.tam_ma
		"evade":   # own evade in points before the cap (Hidden Moon)
			return 0.0 if f.m(x, "no_evade", null) > 0.0 else x.p.evade * 100.0 + f.m(x, "evade", null)
		"since_hit":   # seconds since a hit last landed on the side (Earthen Armour)
			return (f.t - x.last_hit_t) / 1000.0
		"hp_max_lead":   # own maximum health over the foe's, less 1, at least 0 (Mountain's Weight)
			return maxf(0.0, x.hp_max / f.foe_of(x).hp_max - 1.0)
		"state.any":
			return 1.0 if x.state != "" else 0.0
		"state":
			return 1.0 if x.state == r.param else 0.0
		"buff_elements":
			var seen := {}
			for d in x.buffs:
				if d.n > 0.0:
					seen[d.el] = true
			return float(seen.size())
		"fired_within":
			var seen_ids := {}
			for row in x.fire_log:
				if f.t - int(row[0]) <= r.window_ms and (r.what == "all" or (r.what == "tag" and (row[2] as Array).has(r.param))
						or (r.what == "group" and str(row[3]) == r.param) or (r.what == "art" and str(row[1]) == r.param)):
					seen_ids[row[1]] = true
			return float(seen_ids.size())
		"since":
			var last: int = -1
			for row in x.fire_log:
				if str(row[1]) == r.param:
					last = int(row[0])
			return (f.t - last) / 1000.0 if last >= 0 else 1e9
		"step":
			for i in x.p.arts.size():
				if str(x.p.arts[i].id) == r.param:
					return float(x.step[i])
			return 0.0
	return 0.0


## [param s]'s buff stacks of [param el], counting stacks of elements aliased to it (stack_alias).
static func _count_buffs(s: FighterState, el: String) -> float:
	var tot: float = _count(s.buffs, el)
	var alias: Dictionary = s.p.stack_alias
	if not alias.is_empty():
		for x in s.buffs:
			if alias.has(x.el) and (alias[x.el] as Array).has(el):
				tot += x.n
	return tot


static func _count(lst: Array, el: String) -> float:
	var tot: float = 0.0
	for x in lst:
		if x.el == el:
			tot += x.n
	return tot


static func _live_times(times: Array, t: int) -> Array:
	var out: Array = []
	for u in times:
		if int(u) > t:
			out.append(u)
	return out


## True when every condition holds (an "any" holds when one of its list does).
static func holds(f: Fight, s: FighterState, conds: Array, ev: Variant) -> bool:
	for c in conds:
		if c.is_any:
			var one := false
			for x in c.any:
				if holds(f, s, [x], ev):
					one = true
					break
			if not one:
				return false
			continue
		var v: float = read(f, s, c.read, ev)
		var ok: bool
		match c.op:
			"<=":
				ok = v <= c.value
			">=":
				ok = v >= c.value
			"<":
				ok = v < c.value
			">":
				ok = v > c.value
			_:
				ok = v == c.value
		if not ok:
			return false
	return true


## An Effect's scale (Effects rule 8): 1 without one; else read / per, floored unless told not to, capped, >= 0.
static func scale(f: Fight, s: FighterState, e: EffectDef, ev: Variant) -> float:
	if e.scale == null:
		return 1.0
	var n: float = read(f, s, e.scale.read, ev) / e.scale.per
	if e.scale.do_floor:
		n = floorf(n + 1e-9)
	if e.scale.has_cap:
		n = minf(n, e.scale.cap)
	return maxf(0.0, n)


## The sum of stat [param key]'s Effect mods on [param s] in context [param ctx] (the sim's mod): always-on
## Effects whose conditions hold (times their scale), timed mods from events, then banked payloads.
static func mod(f: Fight, s: FighterState, key: String, ctx: Variant) -> float:
	var always: Array = s.p.always_by_key.get(key, _NONE_A)
	if always.is_empty() and s.temp_mods.is_empty() and s.banked.is_empty() and s.state == "":
		return 0.0
	var tot: float = 0.0
	if not always.is_empty():
		var sp: FighterState.ModSplit = s.mod_splits.get(key)
		if sp == null:
			sp = s.mod_split(key, always)
		if not sp.fixed.is_empty():
			tot = _fixed_sum(f, sp, ctx)
		for entry in sp.rest:
			var e: EffectDef = entry[0]
			if not holds(f, s, e.conds, null):
				continue
			var n: float = scale(f, s, e, null)
			if matches(f, entry[2], ctx):
				tot += float(entry[1]) * n
	for m in s.temp_mods:
		if m.key == key and m.until > f.t and matches(f, m.filt, ctx):
			tot += m.v
	if s.state != "":
		var st_mods: Dictionary = s.p.states.get(s.state, _NONE_D).get("mods", _NONE_D)
		if st_mods.has(key):
			var v: float = float(st_mods[key])
			# Unmoved Stance: a stance's speed penalties do not apply
			if not (v < 0.0 and (key == "art_speed" or key == "basic_speed") and mod(f, s, "unmoved", null) > 0.0):
				tot += v
	for x in s.banked:
		for a in x.actions:
			if a.verb == "mod" and (a.arg as Dictionary).has(key) and matches(f, a.arg, ctx):
				tot += float(a.arg[key]) * x.n
	return tot


## The sim's match(): every filter key the context must meet (tags any-of; dtype, with an "elem" art meeting its
## element's usual type; element, kind, status, art_id equal). Mod keys and for/stack are not filters.
static func matches(f: Fight, filt: Dictionary, ctx: Variant) -> bool:
	if filt.is_empty():
		return true
	var c: Dictionary = ctx if ctx is Dictionary else _NONE_D
	for key in filt:
		# one lookup sends each key to its test (perf; the same tests as the chain of names it replaces)
		var fk: int = _FILTER_KIND.get(key if key is String else str(key), 0)
		if fk == 0:
			continue   # a mod key, for, stack...: not a filter
		if fk == 1:   # tags
			var have: Array = c.get("tags", _NONE_A)
			var kind_s: String = str(c.get("kind", ""))
			var one := false
			for tg in filt[key]:
				var tgs: String = str(tg)
				if have.has(tgs) or (tgs == "art" and kind_s == "art"):
					one = true
					break
			if not one:
				return false
		elif fk == 2:   # not_tags: none of these tags (Thousand Talismans)
			var have_n: Array = c.get("tags", _NONE_A)
			var kind_n: String = str(c.get("kind", ""))
			for tg in filt[key]:
				var tgs: String = str(tg)
				if have_n.has(tgs) or (tgs == "art" and kind_n == "art"):
					return false
		elif fk == 3:   # not_art_id: any art but this one (2026-11-26; Remnant Score)
			var nots: Array = filt[key] if filt[key] is Array else [filt[key]]
			if nots.map(func(x): return str(x)).has(str(c.get("art_id", ""))):
				return false
		elif fk == 4:   # is_crit: the hit is (or is not) a crit (Heaven's Eye)
			if bool(c.get("crit", false)) != bool(filt[key]):
				return false
		elif fk == 5:   # dtype
			var got: String = str(c.get("dtype", ""))
			var want: String = str(filt[key])
			if got != want and not (got == "elem" and str(f.k.elem_type.get(str(c.get("element", "")), "")) == want):
				return false
		else:   # _EQ_KEYS: equal
			var k: String = str(key)
			if not c.has(k) or str(c[k]) != str(filt[key]):
				return false
	return true


## The sum of [param sp]'s fixed entries (no conditions, no scale) for context [param ctx], from 0 in list order as
## [method mod] adds them. The sum depends only on the values of the context fields their filters read, so it is kept
## per those values: in a tree of Dictionaries keyed by each field's value (null when absent) when every value is a
## String, StringName, bool or a list of Strings and StringNames (which [method matches] reads through str(), bool()
## or has(), so equal keys give equal answers), else per a [method _ctx_sig] signature. Perf only: the float is the one a full count gives.
static func _fixed_sum(f: Fight, sp: FighterState.ModSplit, ctx: Variant) -> float:
	var nf: int = sp.fields.size()
	var c: Dictionary = ctx if ctx is Dictionary else _NONE_D
	var node: Dictionary = sp.tree
	var kv: Variant = null
	var fast: bool = true
	for i in nf:
		var fld: String = sp.fields[i]
		kv = null
		if c.has(fld):
			kv = c[fld]
			var ty: int = typeof(kv)
			if ty == TYPE_ARRAY:   # a tag list: a key when every tag is a String or StringName
				for tg in kv:
					var tt: int = typeof(tg)
					if tt != TYPE_STRING and tt != TYPE_STRING_NAME:
						fast = false
						break
				if not fast:
					break
			elif ty != TYPE_STRING and ty != TYPE_STRING_NAME and ty != TYPE_BOOL:
				fast = false
				break
		if i < nf - 1:
			var nxt: Variant = node.get(kv)
			if nxt == null:
				nxt = {}
				node[(kv as Array).duplicate() if kv is Array else kv] = nxt   # a copy: the context's list may change
			node = nxt
	var hit: Variant
	var sig: Variant = null
	if fast:
		hit = node.get(kv)
	else:
		sig = _ctx_sig(sp.fields, ctx)
		hit = sp.sums.get(sig) if sig != null else null
	if hit != null:
		return hit
	var tot: float = 0.0
	for entry in sp.fixed:
		if matches(f, entry[2], ctx):
			tot += float(entry[1]) * 1.0   # scale() of an Effect without one
	if fast:
		node[(kv as Array).duplicate() if kv is Array else kv] = tot
	elif sig != null:
		sp.sums[sig] = tot
	return tot


## The context fields [method matches] reads for filter key [param k] (none for a mod key or any other non-filter key).
static func filter_fields(k: String) -> PackedStringArray:
	match k:
		"tags", "not_tags":
			return PackedStringArray(["tags", "kind"])
		"not_art_id":
			return PackedStringArray(["art_id"])
		"is_crit":
			return PackedStringArray(["crit"])
		"dtype":
			return PackedStringArray(["dtype", "element"])
	if k in _EQ_KEYS:
		return PackedStringArray([k])
	return PackedStringArray()


## A signature of [param ctx]'s [param fields] for [method mod]'s cache: two contexts with the same signature give
## every filter on those fields the same answer. Each field is absent or its value in [method @GlobalScope.var_to_str]
## form, length-prefixed, so no two different values share one. Null when a value is of a type it does not vouch for
## (the sum is then read in full).
static func _ctx_sig(fields: PackedStringArray, ctx: Variant) -> Variant:
	if fields.is_empty():
		return ""
	var c: Dictionary = ctx if ctx is Dictionary else _NONE_D
	var sig: String = ""
	for fld in fields:
		if not c.has(fld):
			sig += "-|"
			continue
		var v: Variant = c[fld]
		match typeof(v):
			TYPE_STRING, TYPE_STRING_NAME, TYPE_BOOL, TYPE_INT, TYPE_NIL:
				pass
			TYPE_ARRAY:
				for x in v:
					var tx: int = typeof(x)
					if tx != TYPE_STRING and tx != TYPE_STRING_NAME:
						return null
			_:
				return null
		var txt: String = var_to_str(v)
		sig += str(txt.length()) + ":" + txt + "|"
	return sig


## Raises event [param name] on side [param s] (the sim's fire_event): each listening Effect in order is banked
## when held; else it must match the filter, be allowed by its limits, hold its conditions and pass its chance,
## then it is marked and runs its actions at its scale.
static func fire(f: Fight, s: FighterState, name: String, ev: Dictionary) -> void:
	if f.depth >= MAX_EFFECT_DEPTH:
		return
	f.ev_count += 1   # anything may change from here (Fight.pulse's plain-tick reads)
	var listeners: Array = s.p.listeners.get(name, _NONE_A)
	var is_down: bool = name == "down"
	for e in listeners:
		if is_down and e.actions.any(func(x): return x.verb == "refuse_down" or x.verb == "last_act" or x.verb == "last_act_window"):
			continue   # refusals are Down step 1 and last acts run in the step itself (Fight._defeat_check)
		if e.held:
			bank(f, s, e, ev)
			continue
		# the empty filter, no conditions and no scale are tested here before a call (perf; the same answers)
		if not e.filter.is_empty() and not matches(f, e.filter, ev):
			continue
		if not allowed(f, s, e):
			continue
		if not e.conds.is_empty() and not holds(f, s, e.conds, ev):
			continue
		if e.chance < 1.0 and f.rng.randf() >= e.chance:
			continue
		var n_fire: float = 1.0 if e.scale == null else scale(f, s, e, ev)
		if e.scale_per_pulse >= 0.0:   # the summed scale a pulse may give (Ever-Burning Furnace)
			n_fire = minf(n_fire, e.scale_per_pulse - float(s.eff_pulse_n.get(e.id, 0.0)))
			if n_fire <= 0.0:
				continue
			s.eff_pulse_n[e.id] = float(s.eff_pulse_n.get(e.id, 0.0)) + n_fire
		mark(f, s, e)
		if f._log_enabled:
			f.log_effect(FightLogRow.Kind.EFFECT, s, e.id, [])
		f.depth += 1
		run(f, s, e, e.actions, n_fire, ev)
		f.depth -= 1


## Whether limits let Effect [param e] fire now: per fight, per pulse, its cooldown.
static func allowed(f: Fight, s: FighterState, e: EffectDef) -> bool:
	var st_v: Variant = s.eff_state.get(e.id)   # no eager default: a lookup allocates nothing
	if st_v == null:
		st_v = [0, 0, 0, 0]
		s.eff_state[e.id] = st_v
	var st: Array = st_v
	if e.per_fight >= 0 and st[0] >= e.per_fight:
		return false
	if e.per_pulse >= 0 and st[1] >= e.per_pulse:
		return false
	if e.per_firing >= 0 and st[3] >= e.per_firing:
		return false
	if f.t < st[2]:
		return false
	return true


## Counts a firing of [param e] against its limits.
static func mark(f: Fight, s: FighterState, e: EffectDef) -> void:
	var st: Array = s.eff_state[e.id]   # changed in place (FighterState.eff_state)
	st[0] += 1
	st[1] += 1
	st[3] += 1
	if e.cooldown >= 0.0:
		st[2] = f.t + CombatConstants.ms(e.cooldown)


## Banks a held payload (Effects rule 16): an allowed firing whose conditions hold adds its scale, up to its cap
## (without a cap the new scale replaces the old).
static func bank(f: Fight, s: FighterState, e: EffectDef, ev: Dictionary) -> void:
	if not allowed(f, s, e) or not holds(f, s, e.conds, ev):
		return
	mark(f, s, e)
	var n: float = scale(f, s, e, ev)
	f.log_effect(FightLogRow.Kind.BANK, s, e.id, [n])
	s.mods_ver += 1   # a mod source changes (FighterState.live_key)
	for x in s.banked:
		if x.e == e:
			x.n = n if e.held_cap < 0.0 else minf(e.held_cap, x.n + n)
			return
	var b := FighterState.Banked.new()
	b.e = e
	b.actions = e.actions
	b.n = n if e.held_cap < 0.0 else minf(e.held_cap, n)
	s.banked.append(b)


## Spends payloads held until event [param name]: their non-mod actions run at the banked scale (their mods were read
## live during the hit that spends them), and they leave the bank.
static func spend_banked(f: Fight, s: FighterState, name: String, ev: Dictionary) -> void:
	if s.banked.is_empty():
		return
	var keep: Array[FighterState.Banked] = []
	var i: int = 0
	while i < s.banked.size():   # the sim iterates the live list, so payloads banked meanwhile are seen too
		var x: FighterState.Banked = s.banked[i]
		if x.e.held_until == name:
			var acts: Array[EffectDef.ActionDef] = []
			for a in x.actions:
				if a.verb != "mod":
					acts.append(a)
			run(f, s, x.e, acts, x.n, ev)
		else:
			keep.append(x)
		i += 1
	s.banked = keep
	s.mods_ver += 1


## Runs actions (the sim's do) for side [param s] of Effect [param e] at scale [param n] on event [param ev].
static func run(f: Fight, s: FighterState, e: EffectDef, actions: Array, n: float, ev: Dictionary) -> void:
	f.ev_count += 1
	var o: FighterState = f.foe_of(s)
	var k: CombatConstants = f.k
	for a in actions:
		var arg: Dictionary = a.arg if a.arg is Dictionary else {}
		match a.verb:
			"mod":
				if arg.has("next_art_cost") and e.on != "always":   # waits for the next matching art (2026-11-26)
					var ncf := {}
					for kk in ["group", "tags", "element", "dtype", "art_id"]:
						if arg.has(kk):
							ncf[kk] = arg[kk]
					s.next_cost.append([float(arg.next_art_cost), ncf])
				if e.on != "always":
					s.mods_ver += 1   # timed mods change (FighterState.live_key)
					var dur: float = float(arg.get("for", 0))
					if not bool(arg.get("stack", false)):
						# "while X in the last N s": a new firing refreshes, never stacks
						var kept: Array[FighterState.TempMod] = []
						for m in s.temp_mods:
							if m.eid != e.id:
								kept.append(m)
						s.temp_mods = kept
					var filt := {}
					for kk in ["dtype", "element", "tags", "kind"]:
						if arg.has(kk):
							filt[kk] = arg[kk]
					if arg.has("soul_reflect"):   # Reflect a soul art: charges, each spent by one soul art (W2)
						var until_s: int = f.t + CombatConstants.ms(dur) if dur != 0.0 else FighterState.SOUL_CHARGE_FIGHT
						for _i in range(int(roundf(float(arg.soul_reflect) * n))):
							s.soul_charges.append(until_s)
					if arg.has("curse_reflect"):   # Reflect a curse: charges, each spent by one incoming curse (A Fair Copy)
						var until_c: int = f.t + CombatConstants.ms(dur) if dur != 0.0 else FighterState.SOUL_CHARGE_FIGHT
						for _i in range(int(roundf(float(arg.curse_reflect) * n))):
							s.curse_charges.append(until_c)
					for key in arg:
						if f.is_mod_key(str(key)) and str(key) != "next_art_cost" and str(key) != "soul_reflect" and str(key) != "curse_reflect":
							var tm := FighterState.TempMod.new()
							tm.key = str(key)
							tm.v = float(arg[key]) * n
							tm.until = f.t + CombatConstants.ms(dur) if dur != 0.0 else f.t + 1
							tm.filt = filt
							tm.eid = e.id
							s.temp_mods.append(tm)
			"gain_qi":
				var base_q: float = float(ev.get("amount", 0.0)) if str(arg.get("of", "")) == "amount" else s.qi_max()
				var amt_q: float = float(arg.get("share", 0)) * base_q * n
				s.qi = minf(s.qi_use(), s.qi + amt_q)
			"heal":
				var base_h: float = float(ev.get("amount", 0.0)) if str(arg.get("of", "")) == "amount" else s.hp_max
				var amt_h: float = float(arg.get("share", 0)) * base_h * n
				if bool(arg.get("body_shield", false)):
					s.body_bar += amt_h * f.shield_hold(s)
				else:
					f.heal(s, amt_h, "", bool(arg.get("ignore_taken", false)))
			"free_hit":
				if s.trig_count >= int(k.trig_cap):
					continue
				var budget: float = k.trig_budget * maxf(s.direct_dmg, k.trig_floor_u * s.u_att) - s.trig_dmg
				if budget <= 0.0:
					continue
				s.trig_count += 1
				var before: float = o.hp
				var dt: String = str(arg.get("dtype", "phys"))
				if dt == "same":   # Echo: the same type as the hit that triggered it
					var evd: String = str(ev.get("dtype", ""))
					dt = evd if evd in CombatConstants.DTYPES else "phys"
				f.hit(s, o, float(arg.c) * n, StringName(dt), null, Fight.KIND_TRIGGER, true, [], bool(arg.get("pass_shields", false)))
				var over: float = (before - o.hp) - budget
				if over > 0.0 and not bool(arg.get("outside_budget", false)):
					o.hp += over
					s.dealt -= over
					s.trig_dmg -= over
			"stacks":
				var tgt: FighterState = o if str(arg.get("side", "foe")) == "foe" else s
				var dur_s: float = -1.0 if arg.get("for") == null else float(arg["for"])
				var is_buff: bool = str(arg.get("kind", "buff" if tgt == s else "debuff")) == "buff"   # kind debuff on own
				var from_comp: bool = str(ev.get("kind", "")) == "companion" or bool(arg.get("is_companion", false))
				f.add_stacks(s, tgt, str(arg.el), float(arg.n) * n, dur_s, is_buff, str(arg.get("mark", "")), from_comp)
			"status":
				var spec := StatusSpec.new()
				spec.id = str(arg.id)
				spec.stacks = float(arg.get("stacks", 1)) * n
				spec.chance = float(arg.get("chance", 1.0))
				for kk in arg:
					if not (str(kk) in ["id", "stacks", "chance", "side"]):
						spec.extra[str(kk)] = arg[kk]
				f.apply_status(s, o if str(arg.get("side", "foe")) == "foe" else s, spec)
			"cleanse":
				var by_status: bool = arg.get("status") != null and str(arg.status) != ""
				var curses: float = float(arg.get("curses", 0)) if arg.get("curses") != null else 0.0
				if by_status or curses != 0.0:
					var gone: Array = []
					for sid in s.statuses.keys():
						var st_c: FighterState.StatusState = s.statuses[sid]
						if st_c.fast:
							continue
						if (by_status and sid == str(arg.status)) or (curses != 0.0
								and str(k.status.get(sid, _NONE_D).get("kind", "")) == "curse"):
							gone.append(sid)
					if curses != 0.0:
						gone = gone.slice(0, int(curses * n))
					for sid in gone:
						s.statuses.erase(sid)
					if not gone.is_empty():
						fire(f, o, "cleansed", {"amount": gone.size()})
				else:
					f.cleanse(s, int(float(arg.get("n", 1)) * n), str(arg.get("el", "")))
			"refund":
				s.qi = minf(s.qi_use(), s.qi + minf(1.0, float(arg.get("share", 1.0)) * n) * float(ev.get("cost", 0.0)))
			"burn_qi":
				var base_b: float = float(ev.get("amount", 0.0)) if str(arg.get("of", "amount")) == "amount" else o.qi_max()
				var amt_b: float = float(arg.get("share", 0)) * base_b * n
				var burned_b: float = minf(o.qi, maxf(0.0, amt_b))
				o.qi = maxf(0.0, o.qi - amt_b)
				if arg.get("to_self") != null and float(arg.to_self) != 0.0 and burned_b > 0.0:   # a drain (qi_drained, 2026-11-26)
					var got_b: float = burned_b * float(arg.to_self)
					s.qi = minf(s.qi_use(), s.qi + got_b)
					fire(f, s, "qi_drained", {"amount": got_b})
			"shield":
				if arg.get("refill") != null:   # refill toward the starting bar, never past it (Earthen Armour)
					var cap_b: float = s.p.body_shield * s.hp_max * f.shield_hold(s)
					if s.body_bar < cap_b:
						s.body_bar = minf(cap_b, s.body_bar + float(arg.refill) * cap_b * n)
				else:
					s.body_bar += float(arg.get("body", 0.0)) * s.hp_max * n * f.shield_hold(s)
			"ward_grow":   # Effects rule 6, Grow a ward (W1, 2026-11-26)
				var of_hp: bool = str(arg.get("of", "hp")) == "hp"
				var nw: float = s.sward + float(arg.get("share", 0.0)) * n * (s.hp_max if of_hp else s.sward_peak)
				if not of_hp and not bool(arg.get("past_peak", false)):
					nw = minf(nw, maxf(s.sward, s.sward_peak))
				s.sward = maxf(0.0, nw)
				s.sward_peak = maxf(s.sward_peak, s.sward)
			"release_ward":   # Effects rule 6, Release a ward (W1): what it holds, more per stack consumed
				var left_w: float = s.sward
				s.sward = 0.0
				var kw: float = 0.0
				if arg.has("consume"):
					for x in o.debuffs.duplicate():
						if x.el == str(arg.consume):
							kw += x.n
							x.n = 0.0   # a batch gone mid-pulse no longer ticks (Option B: stacks read at the tick)
							o.debuffs.erase(x)
					o.touch_debuffs()
				var amt_w: float = left_w * (1.0 + float(arg.get("more_per_stack", 0.0)) * kw)
				if amt_w > 0.0:
					var dt_w: String = str(arg.get("dtype", "cold"))
					var got_w: float = DefencePath.defend(f, s, o, amt_w, StringName(dt_w), null,
							{"dtype": dt_w, "kind": "trigger"}, false)
					s.dealt += got_w
			"decoy":   # Effects rule 6, Avoid a hit: grant decoys (W3, 2026-11-26)
				s.decoys += int(roundf(float(arg.get("n", 1)) * n))
			"return_damage":
				# a share of the event's amount strikes the foe through its defence (Thorns: a share of the blocked)
				var amt_r: float = float(arg.get("share", 0.0)) * float(ev.get("amount", 0.0)) * n
				if amt_r > 0.0:
					var dt_r: String = str(arg.get("dtype", "phys"))
					var got_r: float = DefencePath.defend(f, s, o, amt_r, StringName(dt_r), null,
							{"dtype": dt_r, "kind": "trigger"}, false)
					s.dealt += got_r
					f.log_effect(FightLogRow.Kind.RETURN, s, "", [amt_r, got_r, o.hp, o.qi])
			"self_hit":
				f.hit(o, s, float(arg.get("c", 0.0)) * n, StringName(str(arg.get("dtype", "phys"))), null,
						Fight.KIND_TRIGGER, true)
			"emit":
				# raise another event as if it happened (Phantom Dodge: a basic hit counts as an evade)
				if f.depth <= int(k.trig_depth):
					var ev2: Dictionary = ev.duplicate()
					ev2["emitted"] = true
					fire(f, s, str(arg.event), ev2)
			"counter":
				var cid: String = str(arg.id)
				var tgt_c: FighterState = o if str(arg.get("side", "own")) == "foe" else s   # side foe (2026-11-26)
				var cdef: Dictionary = tgt_c.p.counter_def.get(cid, _NONE_D)   # the foe has none: a plain counter on it
				if cdef.get("each_for") != null and float(cdef.each_for) != 0.0:
					# each stack on its own timer; at the cap the oldest is replaced
					var times: Array = _live_times(tgt_c.counter_times[cid], f.t)
					times.sort()
					# a spend (negative add) removes the charges nearest their end; set keeps the newest N (fixed
					# 2026-11-26: both did nothing, and a set added a charge). As engine.py.
					var kk: int = (int(arg.set) - times.size()) if arg.get("set") != null else int(float(arg.get("add", 1)) * n)
					if kk < 0:
						times = times.slice(mini(times.size(), -kk))
					for i in maxi(0, kk):
						times.append(f.t + CombatConstants.ms(float(cdef.each_for)))
					times.sort()
					var tcap: int = int(cdef.get("cap", 0)) if cdef.get("cap") != null else 0
					tgt_c.counter_times[cid] = times.slice(maxi(0, times.size() - tcap)) if tcap > 0 else times
					continue
				var v: float = float(tgt_c.counters.get(cid, 0.0)) + float(arg.get("add", 1)) * n
				if arg.get("set") != null:
					v = float(arg.set)
				var ccap: Variant = cdef.get("cap")
				tgt_c.counters[cid] = maxf(0.0, v if ccap == null else minf(float(ccap), v))
			"timer":
				var tgt_t: FighterState = s if str(arg.get("side", "own")) == "own" else o
				var by: float = float(arg.by) * n
				if tgt_t == o and by > 0.0 and f.m(o, "delay_immune", null) > 0.0:
					continue   # Immovable Mountain: timer delays never land
				if tgt_t == o:
					# a delay: falloff within the window, timer resistance (R1)
					var recent: Array = []
					for x in o.delays:
						if f.t - int(x) < k.delay_window_ms:
							recent.append(x)
					o.delays = recent
					var tr_m: float = f.m(o, "timer_resist", null)
					by = by * pow(k.delay_falloff, float(o.delays.size())) * (1.0 - (o.p.timer_resist + tr_m) / 100.0)
					o.delays.append(f.t)
				var which: String = str(arg.get("which", "all"))
				var idx: Array = []
				for i in tgt_t.ready.size():
					if not (tgt_t == s and int(ev.get("slot", -1)) == i and which == "others"):
						idx.append(i)
				if which == "longest" and not idx.is_empty():
					var best: int = idx[0]
					for i in idx:
						if tgt_t.ready[i] > tgt_t.ready[best]:
							best = i
					idx = [best]
				elif which == "next" and not idx.is_empty():
					var first: int = idx[0]   # least time left, the earlier slot on a tie (Effects rule 6)
					for i in idx:
						if tgt_t.ready[i] < tgt_t.ready[first]:
							first = i
					idx = [first]
				for i in idx:
					var last_ok: int = f.t + k.cooldown_min_ms if tgt_t == s else 0
					tgt_t.ready[i] = maxi(last_ok if by < 0.0 else 0, tgt_t.ready[i] + CombatConstants.ms(by))
			"state":
				var set_to: String = str(arg.set) if arg.get("set") != null else ""
				var new_state: String = "" if (bool(arg.get("toggle", false)) and s.state == set_to) else set_to
				if new_state != s.state:
					s.state_since = f.t
				s.state = new_state
				s.mods_ver += 1
			"summon":
				var base_cd: float = float(arg.get("cd", k.basic_cooldown))
				var cs: float = maxf(0.01, 1.0 + f.m(s, "companion_speed", null) / 100.0)
				var cd_ms: int = CombatConstants.ms(maxf(k.cooldown_min, base_cd / cs))
				s.summons.append([float(arg.get("c", k.summon_c)) * n, StringName(str(arg.get("dtype", "phys"))), cd_ms,
						f.t + cd_ms, f.t + CombatConstants.ms(float(arg.get("for", k.summon_for))), base_cd])
			"fire_art":
				if f.depth > int(k.trig_depth):
					continue
				var which_a: String = str(arg.get("which", "last"))
				var ai: int = -1
				if which_a == "longest":
					for i in s.p.arts.size():
						var x: ArtDef = s.p.arts[i]
						if x.c != 0.0 and x.soul_pct == 0.0 and s.art_stock[i] != 0 and (ai < 0 or x.cd > s.p.arts[ai].cd):
							ai = i
				elif which_a == "last" and arg.get("filter", _NONE_D).get("element") != null:   # the last art of an element
					var el_f: String = str(arg.filter.element)
					for ri in range(s.fire_log.size() - 1, -1, -1):
						var nm: String = str(s.fire_log[ri][1])
						for i in s.p.arts.size():
							if str(s.p.arts[i].id) == nm and str(s.p.arts[i].element) == el_f:
								ai = i
								break
						if ai >= 0:
							break
				elif which_a == "last":
					ai = s.last_art
				else:
					for i in s.p.arts.size():
						if str(s.p.arts[i].id) == which_a:
							ai = i
							break
				if ai < 0:
					continue
				var fa: ArtDef = s.p.arts[ai]
				if fa.is_talisman and s.art_stock[ai] == 0:
					continue
				if fa.c != 0.0 and fa.soul_pct == 0.0:
					if fa.is_talisman and s.art_stock[ai] > 0:
						s.art_stock[ai] -= 1
						s.tal_extra_fired[ai] += 1
					f.hit(s, o, fa.c * float(arg.get("share", 1.0)) * n, fa.dtype, fa, Fight.KIND_ART)
			"consume":
				var tgt_c: FighterState = o if str(arg.get("side", "foe")) == "foe" else s
				var is_debuff: bool = str(arg.get("kind", "debuff")) == "debuff"
				var lst: Array[FighterState.StackBatch] = tgt_c.debuffs if is_debuff else tgt_c.buffs
				Fight._sort_by_until(lst)
				var left: float = float(int(arg.get("n", 1 << 30)))
				var got: float = 0.0
				for x in lst.duplicate():
					if left <= 0.0:
						break
					if x.el != str(arg.el):
						continue
					var kk: float = minf(left, x.n)
					x.n -= kk
					left -= kk
					got += kk
					if x.n <= 0.0:
						lst.erase(x)
				if is_debuff:
					tgt_c.touch_debuffs()
				else:
					tgt_c.touch_buffs()
				if not a.then.is_empty():
					run(f, s, e, a.then, got / float(arg.get("per", 1)), ev)
			"strip":
				var left_s: float = float(int(float(arg.get("n", 1)) * n))
				var pile: String = str(arg.get("el", "")) if arg.get("el") != null else ""
				if pile == "":
					# the largest pile; a tie goes to the pile listed first (both engines, 2026-11-14)
					var best_n: float = -1.0
					for x in o.buffs:
						var cnt: float = _count_buffs(o, x.el)
						if cnt > best_n:
							best_n = cnt
							pile = x.el
				Fight._sort_by_until(o.buffs)
				var taken: float = 0.0
				for x in o.buffs.duplicate():
					if left_s <= 0.0:
						break
					if x.el != pile:
						continue
					var ks: float = minf(left_s, x.n)
					x.n -= ks
					left_s -= ks
					taken += ks
					if bool(arg.get("steal", false)):
						f.steal_batch(s, x, ks)
					if x.n <= 0.0:
						o.buffs.erase(x)
				o.touch_buffs()
				if taken != 0.0 and bool(arg.get("as_status", false)):
					# Unmaking Glass: each stripped stack counts as a status landed
					fire(f, s, "status_applied", {"element": pile, "stacks": taken, "strip": true})
			"refresh":
				var tgt_r: FighterState = o if str(arg.get("side", "foe")) == "foe" else s
				var lst_r: Array = tgt_r.debuffs if str(arg.get("kind", "debuff")) == "debuff" else tgt_r.buffs
				var el_r: String = str(arg.get("el", "")) if arg.get("el") != null else ""
				# the loop only moves expiries: the side, the argument's reads and the floor are the same for every batch
				var me_r: int = f.side_index(s)
				var hold_r: bool = bool(arg.get("hold", false))
				var has_least: bool = arg.get("at_least") != null
				var least_r: int = 0
				var least_set: bool = false
				for x in lst_r:
					if x.src_idx != me_r or (el_r != "" and x.el != el_r):
						continue
					if hold_r:
						x.until = -1
					elif has_least:   # keep it at least this long from now (Fire Feeds Fire)
						if x.until != -1:
							if not least_set:
								least_r = f.t + CombatConstants.ms(float(arg.at_least))
								least_set = true
							x.until = maxi(x.until, least_r)
					elif x.length != -1 and x.until != -1:
						x.until = f.t + x.length
			"protect":
				s.protect[str(arg.el)] = {"for_first": arg.get("for_first"), "swap_buff": bool(arg.get("swap_buff", false))}
			"move_own_debuffs":
				f.move_own_debuffs(s, float(arg.get("pay_per_stack", 0.0)))
			"meter":
				# a counted chance kept between fights (Effects rule 12's exception, 2026-11-26; Playing Past the Break)
				var mid: String = str(arg.get("id", ""))
				if not s.meters.has(mid):
					continue   # a fighter without the meter makes no attempt
				s.meters[mid] = int(s.meters[mid]) + int(floorf(maxf(0.0, float(s.p.meters[mid].get("p", 0.0))) * 1000.0 + 0.5))
				var ok_m: bool = int(s.meters[mid]) >= 1000
				if ok_m:
					s.meters[mid] = int(s.meters[mid]) - 1000
				if f._log_enabled:
					f._row(FightLogRow.Kind.METER, s.label, &"", StringName(mid), [1.0 if ok_m else 0.0, float(s.meters[mid])])
				run(f, s, e, a.then if ok_m else a.otherwise, n, ev)
			"burn_pill":
				# Burn the prepared pill (Effects rule 6, 2026-11-26; Pill Smoke; smoke only): stacks_per_grade x grade debuff
				# stacks of its element on the foe (Water as Ice, none as Wood), failed or not; its fail chance is drawn
				# when between 0 and 1. As engine.py.
				var pill: Dictionary = s.p.pill
				if pill.is_empty() or s.pill_used:
					continue
				s.pill_used = true
				var pel: String = str(pill.get("element", ""))
				if pel == "water":
					pel = "ice"
				elif pel == "":
					pel = "wood"
				var grade: int = int(pill.get("grade", 1))
				f.add_stacks(s, o, pel, float(arg.get("stacks_per_grade", 4)) * grade, float(arg.get("for", 6.0)), false)
				var fail: float = float(pill.get("fail", 0.0))
				var failed: bool = fail >= 1.0 or (fail > 0.0 and f.rng.randf() < fail)
				fire(f, s, "pill_burned", {"element": pel, "grade": float(grade), "failed": 1.0 if failed else 0.0})
			"refuse_down", "last_act", "last_act_window":
				pass   # read by the Down step
			"stop_clock":   # Effects rule 6 (2026-11-26): the side's clock does not run for N s
				var tgt_c: FighterState = s if str(arg.get("side", "foe")) == "own" else o
				var sec: float = float(arg.get("seconds", 0.0)) * n
				if tgt_c == o:
					sec *= maxf(0.0, 1.0 - (o.p.timer_resist + f.m(o, "timer_resist", null)) / 100.0)
				f.stop_clock(tgt_c, CombatConstants.ms(sec))
			"store_damage":
				var inj: FighterState.StatusState = o.statuses.get("internal_injury")
				if inj == null:
					var spec := StatusSpec.new()
					spec.id = "internal_injury"
					spec.extra["every"] = arg.get("every", k.injury_every)
					f.apply_status(s, o, spec)
					inj = o.statuses["internal_injury"]
				inj.stored += float(arg.get("share", 0.0)) * float(ev.get("amount", 0.0)) * n
			"bank":
				pass
			_:
				push_error("EffectRunner: action %s has no branch (Effect %s)" % [a.verb, e.id])
