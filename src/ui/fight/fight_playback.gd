class_name FightPlayback
extends RefCounted
## The fight screen's playback model (design/ux/fight-screen.md, Data Requirements): rebuilds what each side looks
## like at a playback time from a recorded fight's rows ([method GameQuery.practice_fight]). It only reads and adds up
## recorded events, never computes combat, so scrubbing anywhere gives the same picture.
##
## Row layouts are FightLogRow's: PULSE [hp, qi]; ART [cost, hp, qi]; HIT [D, dealt, def_hp, def_qi, att_hp, att_qi];
## TICK [amount, dealt, hp, qi] on [code]other[/code]; QI_TICK [amount, hp, qi] of the foe (side is the status's
## source); SOUL [health removed, linh lực removed, hp, qi] of the foe; REFLECT [amount, dealt, hp, qi] (side reflects
## onto its attacker, the readings are the attacker's); RETURN [amount, dealt, hp, qi] (side's Effect strikes the foe,
## the readings are the foe's); STACKS [n, until_ms, buff 1/0] from side onto other; STATUS
## [stacks, until_ms] onto other; CLEANSE [removed]; STEP [next step]; EMPOWER []; FEED [from slot, to slot, ms];
## EFFECT []; BANK [scale]; DOWN [].
##
## Greybox limits: stacks are summed from their batches and cleanses remove the oldest debuffs first; caps and merges
## inside the engine are not recorded, so a count can differ from the engine's (production/plans/ui-greybox-build.md).

var rows: Array = []
var end_ms: int = 0
## Per side: the largest health and linh lực seen, used as the bars' maximums.
var max_hp := {"A": 1.0, "B": 1.0}
var max_qi := {"A": 1.0, "B": 1.0}
## Per side, per art id: the sorted times it fired.
var fires := {"A": {}, "B": {}}
## Per side, per art id: its cooldown in seconds (from the loadout).
var cooldowns := {"A": {}, "B": {}}
## Per side: true if the fighter carries any Soul art (drives E16 parallel Soul Integrity bar).
var has_soul_art := {"A": false, "B": false}


## Builds the model from [param fight] (a practice_fight result).
static func from_fight(fight: Dictionary) -> FightPlayback:
	var p := FightPlayback.new()
	p.rows = Array(fight.get("rows", []))
	for side in ["A", "B"]:
		var info: Dictionary = fight.get("a" if side == "A" else "b", {})
		if bool(info.get("has_soul_art", false)):
			p.has_soul_art[side] = true
		for art in Array(info.get("arts", [])):
			if art is Dictionary:
				var ad: Dictionary = art as Dictionary
				p.cooldowns[side][str(ad.id)] = float(ad.get("cd", 3.0))
				if (
					str(ad.get("dtype", "")).to_lower() == "soul"
					or str(ad.get("element", "")).to_lower() == "soul"
					or float(ad.get("soul_pct", 0.0)) > 0.0
				):
					p.has_soul_art[side] = true
		for comp in Array(info.get("companions", [])):
			if comp is Dictionary:
				var cid: String = str((comp as Dictionary).get("id", (comp as Dictionary).get("comp_id", "")))
				if cid != "":
					p.cooldowns[side][cid] = float((comp as Dictionary).get("cd", 1.0))
	for r in p.rows:
		p.end_ms = maxi(p.end_ms, int(r.t_ms))
		for reading in hp_qi(r):
			p.max_hp[reading[0]] = maxf(float(p.max_hp[reading[0]]), float(reading[1]))
			p.max_qi[reading[0]] = maxf(float(p.max_qi[reading[0]]), float(reading[2]))
		if str(r.kind) == "art":
			var list: Array = p.fires[str(r.side)].get(str(r.art), [])
			list.append(int(r.t_ms))
			p.fires[str(r.side)][str(r.art)] = list
		elif str(r.kind) == "hit" and str(r.get("hit_kind", "")) == "companion":
			var ckey: String = str(r.art) if str(r.art) != "" else "companion"
			var clist: Array = p.fires[str(r.side)].get(ckey, [])
			clist.append(int(r.t_ms))
			p.fires[str(r.side)][ckey] = clist
	return p


## The other side's label.
static func foe_of(side: String) -> String:
	return "B" if side == "A" else "A"


## The [side, hp, qi] readings a row carries.
static func hp_qi(r: Dictionary) -> Array:
	var v: Array = Array(r.values)
	var side: String = str(r.side)
	match str(r.kind):
		"pulse":
			return [[side, v[0], v[1]]] if v.size() >= 2 else []
		"art":
			return [[side, v[1], v[2]]] if v.size() >= 3 else []
		"hit":
			return [[foe_of(side), v[2], v[3]], [side, v[4], v[5]]] if v.size() >= 6 else []
		"tick", "soul":
			var target: String = str(r.other) if str(r.other) != "" else foe_of(side)
			return [[target, v[v.size() - 2], v[v.size() - 1]]] if v.size() >= 2 else []
		"reflect", "return":
			return [[foe_of(side), v[2], v[3]]] if v.size() >= 4 else []
		"qi_tick":
			var drained: String = str(r.other) if str(r.other) in ["A", "B"] else foe_of(side)
			return [[drained, v[1], v[2]]] if v.size() >= 3 else []
	return []


## How charged an art is at [param t] (0 just fired, 1 ready): the share of the gap between its last firing and its
## next one in the record, or of its cooldown after the last firing.
func charge(side: String, art_id: String, t: float) -> float:
	var times: Array = fires[side].get(art_id, [])
	var last: float = -1.0
	var nxt: float = -1.0
	for tm in times:
		if float(tm) <= t:
			last = float(tm)
		elif nxt < 0.0:
			nxt = float(tm)
	if last < 0.0:
		return clampf(t / nxt, 0.0, 1.0) if nxt > 0.0 else 1.0
	var span: float = (nxt - last) if nxt > 0.0 else float(cooldowns[side].get(art_id, 3.0)) * 1000.0
	return clampf((t - last) / maxf(1.0, span), 0.0, 1.0)


## The state at playback time [param t] (ms): per side health, linh lực, down, each art's tally, stacks, statuses,
## fired Effects; the pulse count; the log rows up to t; and the recent hits, ticks, feeds and fires within
## [param recent_ms] for floating numbers, link lines and flashes.
func state_at(t: float, recent_ms: float = 900.0) -> Dictionary:
	var sides := {}
	for side in ["A", "B"]:
		sides[side] = {
			"hp": max_hp[side],
			"qi": max_qi[side],
			"soul_share": 1.0,
			"dealt_soul": bool(has_soul_art.get(side, false)),
			"last_act_ms": 0.0,
			"counters": {},
			"bind_flame_mode": "",
			"held_rest_until_ms": -1.0,
			"held_rest": false,
			"refuse_down_spent": false,
			"down": false,
			"arts": {},
			"buffs": [],
			"debuffs": [],
			"statuses": {},
			"effects": {},
			"bank": {},
		}
	var log_rows: Array = []
	var recent: Array = []
	var heal_events: Array = []
	var has_hp_reading := {"A": false, "B": false}
	var pulses: int = 0
	for r in rows:
		var tm: float = float(r.t_ms)
		if tm > t:
			break
		var kind: String = str(r.kind)
		var side: String = str(r.side)
		var v: Array = Array(r.values)
		var prev_hp := {"A": float(sides["A"].hp), "B": float(sides["B"].hp)}
		var row_heal_recorded := {"A": false, "B": false}
		for reading in hp_qi(r):
			var r_side: String = str(reading[0])
			var new_hp: float = maxf(0.0, float(reading[1]))
			var new_qi: float = maxf(0.0, float(reading[2]))
			if has_hp_reading.get(r_side, false) and kind in ["art", "pulse", "heal", "heal_restored"]:
				var hp_delta: float = new_hp - float(prev_hp.get(r_side, new_hp))
				if hp_delta >= 1.0:
					row_heal_recorded[r_side] = true
					if t - tm <= recent_ms:
						heal_events.append({
							"side": r_side,
							"amount": hp_delta,
							"t_ms": tm,
							"kind": kind,
							"art": str(r.get("art", "")),
						})
			sides[r_side].hp = new_hp
			sides[r_side].qi = new_qi
			has_hp_reading[r_side] = true
		var target: String = str(r.other) if str(r.other) in ["A", "B"] else foe_of(side)
		# Explicit heal rows or self_heal art rows carrying heal_amt (without double-counting HP delta).
		if kind in ["heal", "heal_restored"]:
			var htarget: String = target if str(r.other) in ["A", "B"] else side
			var hamt: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			if hamt >= 0.5 and htarget in ["A", "B"] and not bool(row_heal_recorded.get(htarget, false)):
				row_heal_recorded[htarget] = true
				if t - tm <= recent_ms:
					heal_events.append({
						"side": htarget,
						"amount": hamt,
						"t_ms": tm,
						"kind": kind,
						"art": str(r.get("art", "")),
					})
		elif kind == "art" and side in ["A", "B"] and not bool(row_heal_recorded.get(side, false)):
			var expl_heal: float = float(r.get("heal_amt", r.get("heal_delta", 0.0)))
			if expl_heal >= 1.0:
				row_heal_recorded[side] = true
				if t - tm <= recent_ms:
					heal_events.append({
						"side": side,
						"amount": expl_heal,
						"t_ms": tm,
						"kind": kind,
						"art": str(r.get("art", "")),
					})
		match kind:
			"pulse":
				if side == "A":
					pulses += 1
			"art":
				var a: Dictionary = _art(sides[side], str(r.art))
				a.count += 1
				a.empowered = false
				if side in ["A", "B"]:
					sides[side].last_act_ms = tm
					if str(r.art) == "the-held-rest":
						sides[side].held_rest_until_ms = maxf(float(sides[side].held_rest_until_ms), tm + 2000.0)
			"hit":
				var hkind: String = str(r.get("hit_kind", ""))
				var key: String = str(r.art) if str(r.art) != "" else ("companion" if hkind == "companion" else "basic")
				var a2: Dictionary = _art(sides[side], key)
				if hkind == "companion":
					a2.count += 1
				a2.dmg += float(v[1]) if v.size() > 1 else 0.0
				if side in ["A", "B"] and hkind != "companion":
					sides[side].last_act_ms = tm
			"soul":
				if side in ["A", "B"]:
					sides[side].dealt_soul = true
				if target in ["A", "B"]:
					if r.has("soul_share"):
						sides[target].soul_share = clampf(float(r.get("soul_share", 1.0)), 0.0, 1.0)
					elif v.size() >= 1:
						var soul_dmg: float = maxf(0.0, float(v[0]))
						var denom: float = maxf(1.0, float(max_hp.get(target, 1.0)))
						sides[target].soul_share = clampf(float(sides[target].soul_share) - soul_dmg / denom, 0.0, 1.0)
			"meter":
				if side in ["A", "B"] and str(r.art) != "" and v.size() >= 1:
					sides[side].counters[str(r.art)] = float(v[0])
			"step":
				_art(sides[side], str(r.art)).step = int(v[0]) if v.size() > 0 else 0
			"empower":
				_art(sides[side], str(r.art)).empowered = true
			"stacks":
				if v.size() < 2:
					continue
				var batch := {"el": str(r.get("art", "")), "n": float(v[0]), "until": float(v[1])}
				sides[target]["buffs" if v.size() > 2 and float(v[2]) > 0.5 else "debuffs"].append(batch)
			"status":
				if v.size() < 2:
					continue
				sides[target].statuses[str(r.get("art", ""))] = {"stacks": float(v[0]), "until": float(v[1])}
			"cleanse":
				var left: float = float(v[0]) if v.size() > 0 else 0.0
				for b in sides[side].debuffs:
					var take: float = minf(left, float(b.n))
					b.n = float(b.n) - take
					left -= take
				if left > 0.0:
					var rem_keys: Array[String] = []
					for sid in sides[side].statuses:
						if left <= 0.0:
							break
						var st_d: Dictionary = sides[side].statuses[sid] as Dictionary
						var st_until: float = float(st_d.get("until", -1.0))
						if st_until >= 0.0 and st_until <= tm:
							continue
						var cur_s: float = maxf(0.0, float(st_d.get("stacks", 0.0)))
						var take_s: float = minf(left, cur_s)
						st_d["stacks"] = cur_s - take_s
						left -= take_s
						if float(st_d["stacks"]) <= 0.001:
							rem_keys.append(str(sid))
					for rk in rem_keys:
						sides[side].statuses.erase(rk)
			"effect":
				var eff_id: String = str(r.art)
				sides[side].effects[eff_id] = int(sides[side].effects.get(eff_id, 0)) + 1
				var eff_l: String = eff_id.to_lower()
				if eff_l == "bind-the-flame-fuse":
					sides[side].bind_flame_mode = "fuse"
				elif eff_l == "bind-the-flame-wall":
					sides[side].bind_flame_mode = "wall"
				elif eff_l == "held-rest-start":
					sides[side].held_rest_until_ms = maxf(float(sides[side].held_rest_until_ms), tm + 2000.0)
				elif bool(r.get("refuse_down", false)) or eff_l.contains("refuse_down") or eff_l.contains("grave-silk") or eff_l.contains("nine-wicks") or eff_l.contains("nine_wicks") or eff_l.contains("blood-debt") or eff_l.contains("last breath"):
					sides[side].refuse_down_spent = true
			"bank":
				sides[side].bank[str(r.art)] = float(v[0]) if v.size() > 0 else 0.0
				if side in ["A", "B"] and str(r.art) != "" and v.size() > 0:
					sides[side].counters[str(r.art)] = float(v[0])
			"down":
				sides[side].down = true
		log_rows.append(r)
		if t - tm <= recent_ms and kind in ["hit", "tick", "feed", "art", "heal", "heal_restored"]:
			if bool(row_heal_recorded.get("A", false)) or bool(row_heal_recorded.get("B", false)):
				var r_copy: Dictionary = r.duplicate()
				var h_side: String = "A" if bool(row_heal_recorded.get("A", false)) else "B"
				for he in heal_events:
					if is_equal_approx(float(he.t_ms), tm) and str(he.side) == h_side:
						r_copy["heal_delta"] = float(he.amount)
						break
				recent.append(r_copy)
			else:
				recent.append(r)
	for side in ["A", "B"]:
		sides[side].buff_totals = _totals(sides[side].buffs, t)
		sides[side].debuff_totals = _totals(sides[side].debuffs, t)
		var live := {}
		for sid in sides[side].statuses:
			var st: Dictionary = sides[side].statuses[sid]
			if float(st.until) < 0.0 or float(st.until) > t:
				live[sid] = st
		sides[side].statuses = live
		sides[side].held_rest = (
			float(sides[side].held_rest_until_ms) > t
			or live.has("held_rest")
			or float(sides[side].counters.get("held_rest", 0.0)) >= 1.0
		)
	return {"sides": sides, "pulses": pulses, "log": log_rows, "recent": recent, "heal_events": heal_events}


static func _art(side_state: Dictionary, id: String) -> Dictionary:
	if not side_state.arts.has(id):
		side_state.arts[id] = {"count": 0, "dmg": 0.0, "step": 0, "empowered": false}
	return side_state.arts[id]


## Live stacks per element at [param t]: {element: {n, until (the latest expiry, -1 none)}}.
static func _totals(batches: Array, t: float) -> Dictionary:
	var out := {}
	for b in batches:
		var live: bool = float(b.until) < 0.0 or float(b.until) > t
		if not live or float(b.n) <= 0.0:
			continue
		var cur: Dictionary = out.get(str(b.el), {"n": 0.0, "until": 0.0})
		cur.n = float(cur.n) + float(b.n)
		cur.until = -1.0 if float(b.until) < 0.0 or float(cur.until) < 0.0 else maxf(float(cur.until), float(b.until))
		out[str(b.el)] = cur
	return out
