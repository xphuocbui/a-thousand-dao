class_name TieTick
extends RefCounted
## NPC Relationships' season step S8b (design/gdd/npc-relationships.md rule 9), run by the Living World Tick after S8.
## A season's sources queue changes (enqueue); S8b applies them in seven steps: (1) deaths and inheritance (rule 13),
## (2) ends (betrayals, tie_end, faded parts of the people touched), (3) evictions for lost notability (rule 6),
## (4) strength changes on parts that exist (Formula C), (5) new parts and deeds with eviction (rules 7, 10),
## (6) hardening (rule 11), (7) the hook pass (rule 15a). Only people named in a queued change are touched, plus the
## player's sweep and the hook pass. No randomness: order is the queue's (event-log) order, then ids.
##
## Queue entries ({kind, ...}): death {dead, killer, known, place, cause, event}; soft {holder, other, sk, delta, deed,
## cause}; debt {debtor, creditor, delta, cause}; pinned {a, b, pk, authored}; betrayal {betrayer, betrayed, cause};
## end {a, b, reason}; repay {debtor, creditor}; notability {pid}.

const QUEUE := "w_tie_queue"


## Queues [param change] for this season's S8b.
static func enqueue(db: WorldDB, change: Dictionary) -> void:
	var q: Dictionary = db.get_record("world", QUEUE)
	if q.is_empty():
		q = {"id": QUEUE, "items": []}
		db.add("world", q)
	q.items.append(change)


## The queued changes (not yet applied).
static func queued(db: WorldDB) -> Array:
	return db.get_record("world", QUEUE).get("items", [])


## The last run's timings in microseconds (S8b whole, and its hook pass), for AC-NR-31's measurement.
static var last_us: Array = [0, 0]
## The last hook pass's counts: [people marked, people recomputed] (observation for AC-NR-31).
static var last_counts: Array = [0, 0, 0]


## S8b for [param season] (an absolute season). Returns the ids of the events logged.
static func run(gd: GameData, db: WorldDB, season: int) -> Array:
	if not Ties.enabled(gd):
		return []
	var t_run: int = Time.get_ticks_usec()
	var items: Array = queued(db).duplicate()
	var q: Dictionary = db.get_record("world", QUEUE)
	if not q.is_empty():
		q["items"] = []
	var dead_set := {}
	for it in items:
		if str(it.kind) == "death":
			dead_set[str(it.dead)] = it
	var touched := {}
	var news: Array = []
	# 1. deaths and inheritance, in ascending dead-person id
	var dead_ids: Array = _sort_ids(dead_set.keys())
	var passed := {}   # each dead person passes ties on once
	for did in dead_ids:
		if passed.has(did):
			continue
		passed[did] = true
		news.append_array(_inherit(gd, db, dead_set[did], dead_set, season, touched))
	var live: Array = []
	var has_dead: bool = not dead_set.is_empty()
	for it in items:
		if str(it.kind) != "death" and (not has_dead or not _names_dead(it, dead_set)):
			live.append(it)
	# 2. ends
	for it in live:
		match str(it.kind):
			"betrayal":
				_betray(gd, db, it, season, touched)
			"end":
				var rec: Dictionary = db.tie_between(str(it.a), str(it.b))
				if not rec.is_empty():
					Ties.end_record(gd, db, rec, str(it.get("reason", "parted")), season)
				touched[str(it.a)] = true
				touched[str(it.b)] = true
			"repay":
				_repay(gd, db, it, season, touched)
	for pid in touched:
		Ties.sweep(gd, db, str(pid), season)
	# 3. evictions for lost notability
	for it in live:
		if str(it.kind) == "notability" and not Ties.notable(gd, db, str(it.pid)):
			_evict_to_limit(gd, db, str(it.pid), season)
	# 4. strength changes on parts that exist, then 5. new parts and deeds
	var later: Array = []
	for it in live:
		var k_it: String = str(it.kind)
		if k_it == "soft" or k_it == "debt":
			if _exists(gd, db, it, season):
				_apply(gd, db, it, season, touched)
			else:
				later.append(it)
	for it in live:
		if str(it.kind) == "pinned":
			Ties.add_pinned(gd, db, str(it.a), str(it.b), str(it.pk), season, bool(it.get("authored", false)))
			touched[str(it.a)] = true
			touched[str(it.b)] = true
	for it in later:
		_apply(gd, db, it, season, touched)
	# 6. hardening on every direction touched
	var ids: Array = _sort_ids(touched.keys())
	for pid in ids:
		harden(gd, db, str(pid), season)
	# 7. the hook pass
	var t_hook: int = Time.get_ticks_usec()
	hook_pass(gd, db, season)
	last_us = [Time.get_ticks_usec() - t_run, Time.get_ticks_usec() - t_hook]
	return news


static func _id_key(s: String) -> int:
	if s.length() <= 1:
		return 0
	var sub: String = s.substr(1)
	return int(sub) if sub.is_valid_int() else 0


static func _sort_ids(ids: Array) -> Array:
	var n: int = ids.size()
	if n <= 1:
		return ids
	var pairs: Array = []
	pairs.resize(n)
	for i in n:
		var s: String = str(ids[i])
		pairs[i] = [_id_key(s), s]
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		var ka: int = int(a[0])
		var kb: int = int(b[0])
		return ka < kb if ka != kb else str(a[1]) < str(b[1]))
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = pairs[i][1]
	return out


static func _id_lt(x: String, y: String) -> bool:
	var nx: int = _id_key(x)
	var ny: int = _id_key(y)
	return nx < ny if nx != ny else x < y


static func _names_dead(it: Dictionary, dead_set: Dictionary) -> bool:
	for k in ["holder", "other", "debtor", "creditor", "a", "b", "betrayer", "betrayed", "pid"]:
		if it.has(k) and dead_set.has(str(it[k])):
			return true
	return false


static func _exists(gd: GameData, db: WorldDB, it: Dictionary, season: int) -> bool:
	var c: Dictionary = Ties.cfg(gd)
	if str(it.kind) == "debt":
		var r: Dictionary = db.tie_between(str(it.debtor), str(it.creditor))
		return not r.is_empty() and Ties.debt_s(c, r, season) > 0
	var rec: Dictionary = db.tie_between(str(it.holder), str(it.other))
	return not rec.is_empty() and str(rec.get("soft", {}).get("kind", "")) == str(it.sk) and Ties.soft_s(c, rec, str(it.holder), season) > 0


static func _apply(gd: GameData, db: WorldDB, it: Dictionary, season: int, touched: Dictionary) -> void:
	if str(it.kind) == "debt":
		Ties.write_debt(gd, db, str(it.debtor), str(it.creditor), int(it.delta), season, {"cause": it.get("cause", {})})
		touched[str(it.debtor)] = true
		touched[str(it.creditor)] = true
	else:
		Ties.write_soft(gd, db, str(it.holder), str(it.other), str(it.sk), int(it.delta), season,
			{"deed": bool(it.get("deed", false)), "cause": it.get("cause", {})})
		touched[str(it.holder)] = true
		touched[str(it.other)] = true


# --- Rule 12: betrayal ---------------------------------------------------------------------------------------------

static func _betray(gd: GameData, db: WorldDB, it: Dictionary, season: int, touched: Dictionary) -> void:
	var a: String = str(it.betrayed)
	var b: String = str(it.betrayer)
	var rec: Dictionary = db.tie_between(a, b)
	touched[a] = true
	touched[b] = true
	if not rec.is_empty():
		var updated: Dictionary = rec.duplicate(false)
		var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
		for k in ["ket_nghia", "dao_lu", "su_do"]:
			if new_pin.has(k):
				Ties.end_part(db, rec, k, "betrayed", season)
			new_pin.erase(k)
		updated["pin"] = new_pin
		updated["favour"] = ""
		db.put(Ties.TABLE, updated)
	var d: int = int(it.get("delta", Ties.cfg(gd).delta.betrayal_enmity))
	# in place, needing no room (rule 9 step 2): an existing record keeps its slot
	Ties.write_soft(gd, db, a, b, "enmity", d, season, {"deed": true, "cause": it.get("cause", {"kind": "betrayal"})})


# --- Rule 14: repaying a debt ---------------------------------------------------------------------------------------

static func _repay(gd: GameData, db: WorldDB, it: Dictionary, season: int, touched: Dictionary) -> void:
	var rec: Dictionary = db.tie_between(str(it.debtor), str(it.creditor))
	if rec.is_empty() or Dictionary(rec.get("debt", {})).is_empty():
		return
	Ties.end_part(db, rec, "debt", "repaid", season, rec.debt.get("cause", {}))
	rec["debt"] = {}
	var soft: Dictionary = rec.get("soft", {})
	var c: Dictionary = Ties.cfg(gd)
	if soft.is_empty() or str(soft.kind) == "friend":
		var cur: int = Ties.soft_s(c, rec, str(rec.a), season) if not soft.is_empty() else 0
		rec["soft"] = {"kind": "friend", "s": maxi(cur, 100 * int(c.delta.repay_friend)), "set": season,
			"cause": soft.get("cause", {"kind": "rescue"})}
	db.put(Ties.TABLE, rec)
	touched[str(it.debtor)] = true
	touched[str(it.creditor)] = true


# --- Rule 6: lost notability -------------------------------------------------------------------------------------

static func _evict_to_limit(gd: GameData, db: WorldDB, pid: String, season: int) -> void:
	var c: Dictionary = Ties.cfg(gd)
	var mine: Array = Ties.soft_only(db, pid)
	var extra: int = mine.size() - Ties.soft_limit(gd, db, pid)
	if extra <= 0:
		return
	var cands: Array = []
	cands.resize(mine.size())
	for i in mine.size():
		var r: Dictionary = mine[i]
		cands[i] = [Ties.evict_s(c, r, season), Ties._set_of(r), Ties._other(r, pid), r]
	cands.sort_custom(func(x, y):
		return x[0] < y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and str(x[2]) < str(y[2])))))
	for i in extra:
		Ties.end_record(gd, db, cands[i][3], "evicted", season)


# --- Rule 11: hardening -------------------------------------------------------------------------------------------

## Rule 11: every enmity [param pid] holds (or is held at) whose current strength reaches feud_threshold becomes a
## pinned blood feud on the same record, that direction only.
static func harden(gd: GameData, db: WorldDB, pid: String, season: int) -> void:
	var raw: Array = db.ties_of_any(pid)
	if raw.is_empty():
		return
	var has_enmity: bool = false
	for r0 in raw:
		var sv: Variant = (r0 as Dictionary).get("soft", null)
		if sv is Dictionary and str((sv as Dictionary).get("kind", "")) == "enmity":
			has_enmity = true
			break
	if not has_enmity:
		return
	var c: Dictionary = Ties.cfg(gd)
	var thresh: int = 100 * int(c.feud_threshold)
	for rec in db.ties_of(pid):
		var soft: Dictionary = rec.get("soft", {})
		if str(soft.get("kind", "")) != "enmity":
			continue
		for h in Dictionary(soft.dir).keys():
			if Ties.soft_s(c, rec, str(h), season) >= thresh:
				var cause: Dictionary = soft.dir[h].get("cause", {})
				var target: String = Ties._other(rec, str(h))
				Ties.set_feud(gd, db, str(h), target, season, {"inherited": false, "generation": 0, "cause": cause})
				rec = db.tie_between(str(h), target)
				soft = rec.get("soft", {})
				if str(soft.get("kind", "")) != "enmity":
					break


# --- Rule 13: death passes ties on --------------------------------------------------------------------------------

## The dead person's close ties (kin, master, disciples, kết nghĩa, đạo lữ) by kind, and their records.
static func close_ties(db: WorldDB, did: String) -> Dictionary:
	return _close(db, did)


static func _close(db: WorldDB, did: String, ties_opt: Variant = null) -> Dictionary:
	var out := {"dao_lu": [], "master": [], "kin": [], "ket_nghia": [], "disciples": [], "all": []}
	var ties_list: Array = ties_opt as Array if ties_opt is Array else db.ties_of(did)
	for rec in ties_list:
		var o: String = Ties._other(rec, did)
		var pin: Dictionary = rec.get("pin", {})
		var close: bool = false
		if pin.has("dao_lu"):
			out.dao_lu.append(o)
			close = true
		if pin.has("su_do"):
			if str(pin.su_do) == did:
				out.disciples.append(o)
			else:
				out.master.append(o)
			close = true
		if pin.has("kin"):
			out.kin.append(o)
			close = true
		if pin.has("ket_nghia"):
			out.ket_nghia.append(o)
			close = true
		if close:
			out.all.append(o)
	return out


static func _eldest_first(db: WorldDB, ids: Array) -> Array:
	var n: int = ids.size()
	if n <= 1:
		return ids.duplicate()
	var pairs: Array = []
	pairs.resize(n)
	for i in n:
		var s: String = str(ids[i])
		var by: int = int(db.peek_record("people", s).get("born_year", 0))
		pairs[i] = [by, _id_key(s), s]
	pairs.sort_custom(func(x: Array, y: Array) -> bool:
		var bx: int = int(x[0])
		var by: int = int(y[0])
		if bx != by:
			return bx < by
		var kx: int = int(x[1])
		var ky: int = int(y[1])
		return kx < ky if kx != ky else str(x[2]) < str(y[2]))
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = pairs[i][2]
	return out




## Children of [param did] (people whose World DB parent is the dead), eldest first. No parents are generated yet.
static func _children(db: WorldDB, did: String) -> Array:
	return _eldest_first(db, db.children_of(did))


static func _uniq_add(lst: Array, ids: Array, struck: Dictionary, n: int) -> void:
	for x in ids:
		if lst.size() >= n:
			return
		var sx: String = str(x)
		if not struck.has(sx) and not lst.has(sx):
			lst.append(sx)


static func _inherit(gd: GameData, db: WorldDB, death: Dictionary, dead_set: Dictionary, season: int, touched: Dictionary) -> Array:
	var c: Dictionary = Ties.cfg(gd)
	var did: String = str(death.dead)
	var killer: String = str(death.get("killer", ""))
	var known: bool = killer != "" and bool(death.get("known", true)) and not dead_set.has(killer)
	var payload := {"dead": did, "killer": killer if known else "", "place": str(death.get("place", "")),
		"cause": str(death.get("cause", "")), "season": season, "event": str(death.get("event", ""))}
	var dead_ties: Array = db.ties_of(did)
	var close: Dictionary = _close(db, did, dead_ties)
	var children: Array = _children(db, did)
	var disciples: Array = _eldest_first(db, close.disciples)
	var nf: int = int(c.inherit_feud_max)
	var nm: int = int(c.mourner_max)
	# mourners, closest first: đạo lữ, the master, other kin (children eldest first, then the rest eldest first),
	# kết nghĩa, other disciples (eldest first); heirs are taken out by the caller's struck set
	var other_kin: Array = []
	for x in close.kin:
		if not children.has(x):
			other_kin.append(x)
	var mourn_order: Array = Array(close.dao_lu) + Array(close.master) + children \
		+ _eldest_first(db, other_kin) + Array(close.ket_nghia) + disciples
	var base_struck := {}
	for x in dead_set:
		base_struck[str(x)] = true
	base_struck[did] = true
	# a known kill
	if known:
		var struck: Dictionary = base_struck.duplicate()
		struck[killer] = true
		var av: Array = []
		for o in close.all:
			var so: String = str(o)
			if struck.has(so):
				continue
			var r: Dictionary = db.tie_between(so, killer)
			if r.is_empty():
				continue
			if Dictionary(r.get("feud", {})).has(so):
				av.append([1000000, _id_key(so), so])
			elif str(r.get("soft", {}).get("kind", "")) == "enmity":
				var es: int = Ties.soft_s(c, r, so, season)
				if es > 0:
					av.append([es, _id_key(so), so])
		if av.size() > 1:
			av.sort_custom(func(x: Array, y: Array) -> bool:
				var sx: int = int(x[0])
				var sy: int = int(y[0])
				if sx != sy:
					return sx > sy
				var kx: int = int(x[1])
				var ky: int = int(y[1])
				return kx < ky if kx != ky else str(x[2]) < str(y[2]))
		var avengers: Array = []
		for ae in av:
			avengers.append(ae[2])
		var heirs: Array = []
		_uniq_add(heirs, avengers, struck, nf)
		_uniq_add(heirs, children, struck, nf)
		_uniq_add(heirs, disciples, struck, nf)
		for h in heirs:
			var own: bool = avengers.has(h)
			Ties.set_feud(gd, db, h, killer, season, {"inherited": not own, "generation": 0,
				"cause": {"kind": "kill" if own else "inherited", "death": payload}})
			touched[h] = true
		var mourners: Array = []
		var taken: Dictionary = struck.duplicate()
		for h in heirs:
			taken[h] = true
		_uniq_add(mourners, mourn_order, taken, nm)
		for m in mourners:
			Ties.write_soft(gd, db, m, killer, "enmity", int(c.inherit_enmity), season,
				{"floor": true, "outside_cap": true, "cause": {"kind": "inherited", "death": payload}})
			touched[m] = true
		touched[killer] = true
	# feuds the dead held
	for rec in dead_ties:
		var rec_id: String = str(rec.get("id", ""))
		if rec_id != "" and not db.has_record(Ties.TABLE, rec_id):
			continue
		var fd: Dictionary = rec.get("feud", {}).get(did, {})
		if fd.is_empty():
			continue
		var target: String = Ties._other(rec, did)
		if dead_set.has(target):
			continue
		var struck2: Dictionary = base_struck.duplicate()
		struck2[target] = true
		var heirs2: Array = []
		_uniq_add(heirs2, children, struck2, nf)
		_uniq_add(heirs2, disciples, struck2, nf)
		var origin: Dictionary = fd.get("cause", {}).get("origin", fd.get("cause", {}).get("death", payload))
		var gen: int = int(fd.get("generation", 0)) + 1
		var cause := {"kind": "inherited", "death": payload, "origin": origin, "generation": gen}
		for h in heirs2:
			if bool(fd.get("inherited", false)):
				Ties.write_soft(gd, db, h, target, "enmity", int(c.inherit_enmity), season, {"floor": true, "outside_cap": true, "cause": cause})
			else:
				Ties.set_feud(gd, db, h, target, season, {"inherited": true, "generation": gen, "cause": cause})
			touched[h] = true
		var taken2: Dictionary = struck2.duplicate()
		for h in heirs2:
			taken2[h] = true
		var mourners2: Array = []
		_uniq_add(mourners2, mourn_order, taken2, nm)
		for m in mourners2:
			Ties.write_soft(gd, db, m, target, "enmity", int(c.inherit_enmity), season, {"floor": true, "outside_cap": true, "cause": cause})
			touched[m] = true
		touched[target] = true
	# debts owed to the dead pass to the heirs (children then disciples); debts the dead owed are cancelled
	for rec in dead_ties:
		var rec_id: String = str(rec.get("id", ""))
		if rec_id != "" and not db.has_record(Ties.TABLE, rec_id):
			continue
		var debt: Dictionary = rec.get("debt", {})
		if debt.is_empty() or str(debt.debtor) == did:
			continue
		var debtor: String = str(debt.debtor)
		if dead_set.has(debtor):
			continue
		var s: int = int(floor(float(Ties.debt_s(c, rec, season)) * float(c.inherit_debt)))
		if s < 100:
			continue
		var struck3: Dictionary = base_struck.duplicate()
		struck3[debtor] = true
		var heirs3: Array = []
		_uniq_add(heirs3, children, struck3, nf)
		_uniq_add(heirs3, disciples, struck3, nf)
		for h in heirs3:
			Ties.write_debt(gd, db, debtor, h, int(s / 100), season, {"floor": true, "cause": {"kind": "inherited", "death": payload}})
			touched[h] = true
		touched[debtor] = true
	# every record of the dead ends; a feud or enmity toward the dead ends with its reason (rule 1b)
	var news: Array = []
	for rec in dead_ties:
		var rec_id: String = str(rec.get("id", ""))
		if rec_id != "" and not db.has_record(Ties.TABLE, rec_id):
			continue
		var o: String = Ties._other(rec, did)
		touched[o] = true
		var reason: String = "partner_died"
		var held: bool = Dictionary(rec.get("feud", {})).has(o) or (str(rec.get("soft", {}).get("kind", "")) == "enmity" and Ties.soft_s(c, rec, o, season) > 0)
		if held:
			if known and (killer == o or _hates(gd, db, killer, did, season)):
				reason = "avenged"
			elif known:
				reason = "slain"
			else:
				reason = "target_died"
		elif Dictionary(rec.get("feud", {})).has(did) and dead_set.has(o):
			# rule 1b precedence: the holder and the target both die this season: the target's reason wins
			var od: Dictionary = dead_set[o]
			var o_known: bool = str(od.get("killer", "")) != "" and bool(od.get("known", true)) and not dead_set.has(str(od.killer))
			if o_known and str(od.killer) == did:
				reason = "avenged"
			elif o_known:
				reason = "slain"
			else:
				reason = "target_died"
		elif Dictionary(rec.get("feud", {})).has(did):
			reason = "holder_died"
		Ties.end_record(gd, db, rec, reason, season, payload)
	return news


static func _hates(gd: GameData, db: WorldDB, who: String, target: String, season: int) -> bool:
	var r: Dictionary = db.tie_between(who, target)
	if r.is_empty():
		return false
	return Dictionary(r.get("feud", {})).has(who) or (str(r.get("soft", {}).get("kind", "")) == "enmity" and Ties.soft_s(Ties.cfg(gd), r, who, season) > 0)


# --- Rule 15a: the hook pass --------------------------------------------------------------------------------------

## Rule 15a: the master and đạo lữ cultivation rows (source `tie`): a disciple whose master lives and is of a higher
## realm gets master_cult_pct; each đạo lữ pair in the same place gets daolu_cult_pct each. Written to each person's
## `tie_rows` (sorted by source, then the other person). Incremental (AC-NR-31): only the people WorldDB marked (a hook
## record written or dropped, a realm or place changed) and a rolling 1 / hook_slice_k of the hook records are
## recomputed; a full pass (the first, or [param full]) recomputes everyone holding rows or a hook record.
static func hook_pass(gd: GameData, db: WorldDB, season: int, full: bool = false) -> void:
	var c: Dictionary = Ties.cfg(gd)
	var meta: Dictionary = db.get_record("world", "w_tie_rows")
	if meta.is_empty():
		meta = {"id": "w_tie_rows", "holders": {}}
		db.add("world", meta)
	var hooks: Array = db.hook_ties()
	var todo := {}
	var marked: Array = db.take_hook_dirty()
	last_counts = [marked.size(), 0, 0]
	for pid in marked:   # a marked person and their hook partners (whose rows read the person's realm/place)
		var spid: String = str(pid)
		todo[spid] = true
		for rec in db.hook_ties_of(spid):
			todo[Ties._other(rec, spid)] = true
	if full or not bool(meta.get("inc", false)):
		for pid in meta.get("holders", {}):
			todo[str(pid)] = true
		for rec in hooks:
			todo[str(rec.a)] = true
			todo[str(rec.b)] = true
		meta["inc"] = true
	else:   # the safety net: a rolling slice, so a place or realm change no write site marked is caught within k seasons
		var k: int = maxi(1, int(c.get("hook_slice_k", 8)))
		for i in range(posmod(season, k), hooks.size(), k):
			todo[str(hooks[i].a)] = true
			todo[str(hooks[i].b)] = true
	last_counts[1] = todo.size()
	var holders: Dictionary = meta.get("holders", {})
	var m_pct: float = float(c.master_cult_pct)
	var d_pct: float = float(c.daolu_cult_pct)
	for pid in todo:
		var spid: String = str(pid)
		var p: Dictionary = db.peek_record("people", spid)
		if p.is_empty():
			holders.erase(pid)
			continue
		if not bool(p.get("alive", false)):
			if p.has("tie_rows"):
				p.erase("tie_rows")
				db.set_s2_tie_cult_pct(spid, 0.0)
			holders.erase(pid)
			continue
		var prev_rows: Variant = p.get("tie_rows", null)
		var p_hooks: Array = db.hook_ties_of(spid)
		if p_hooks.is_empty():
			if p.has("tie_rows"):
				p.erase("tie_rows")
				db.set_s2_tie_cult_pct(spid, 0.0)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, null, season)
			holders.erase(pid)
			continue
		var p_realm: int = int(p.get("realm_index", 0))
		var p_loc: String = str(p.get("location_id", ""))
		var has_loc: bool = p_loc != ""
		var d_cnt: int = 0
		var m_cnt: int = 0
		var d0: String = ""
		var m0: String = ""
		var d_all := PackedStringArray()
		var m_all := PackedStringArray()
		for rec in p_hooks:
			var pin: Dictionary = rec.get("pin", {})
			var ra: String = str(rec.a)
			var oid: String = str(rec.b) if ra == spid else ra
			var want_m: bool = pin.has("su_do") and str(pin.su_do) == oid
			var want_d: bool = has_loc and pin.has("dao_lu")
			if not want_m and not want_d:
				continue
			var o: Dictionary = db.peek_record("people", oid)
			if not bool(o.get("alive", false)):
				continue
			if want_m and int(o.get("realm_index", 0)) > p_realm:
				if m_cnt == 0:
					m0 = oid
				else:
					if m_cnt == 1:
						m_all.append(m0)
					m_all.append(oid)
				m_cnt += 1
			if want_d and p_loc == str(o.get("location_id", "")):
				if d_cnt == 0:
					d0 = oid
				else:
					if d_cnt == 1:
						d_all.append(d0)
					d_all.append(oid)
				d_cnt += 1
		var tot: int = d_cnt + m_cnt
		if tot == 0:
			if p.has("tie_rows"):
				p.erase("tie_rows")
				db.set_s2_tie_cult_pct(spid, 0.0)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, null, season)
			holders.erase(pid)
		elif tot == 1:
			var want_src: String = "dao_lu" if d_cnt == 1 else "master"
			var want_with: String = d0 if d_cnt == 1 else m0
			var want_val: float = d_pct if d_cnt == 1 else m_pct
			var changed: bool = true
			if prev_rows is Array:
				var prev_a: Array = prev_rows as Array
				if prev_a.size() == 1:
					var p0: Dictionary = prev_a[0]
					changed = p0.with != want_with or p0.source != want_src or float(p0.value) != want_val or str(p0.get("stat", "")) != "cultivation_speed_pct"
			if changed:
				var rows: Array = [{"stat": "cultivation_speed_pct", "value": want_val, "source": want_src, "with": want_with}]
				p["tie_rows"] = rows
				db.set_s2_tie_cult_pct(spid, want_val)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, rows, season)
			holders[pid] = true
		elif tot == 2 and d_cnt == 1:
			var changed: bool = true
			if prev_rows is Array:
				var prev_a: Array = prev_rows as Array
				if prev_a.size() == 2:
					var p0: Dictionary = prev_a[0]
					var p1: Dictionary = prev_a[1]
					changed = p0.with != d0 or p0.source != "dao_lu" or float(p0.value) != d_pct or str(p0.get("stat", "")) != "cultivation_speed_pct" \
						or p1.with != m0 or p1.source != "master" or float(p1.value) != m_pct or str(p1.get("stat", "")) != "cultivation_speed_pct"
			if changed:
				var rows: Array = [
					{"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": d0},
					{"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": m0},
				]
				p["tie_rows"] = rows
				db.set_s2_tie_cult_pct(spid, d_pct + m_pct)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, rows, season)
			holders[pid] = true
		else:
			if d_cnt > 1:
				d_all.sort()
			if m_cnt > 1:
				m_all.sort()
			var changed: bool = true
			if prev_rows is Array:
				var prev_a: Array = prev_rows as Array
				if prev_a.size() == tot:
					changed = false
					var idx_r: int = 0
					if d_cnt == 1:
						var pd: Dictionary = prev_a[0]
						if pd.with != d0 or pd.source != "dao_lu" or float(pd.value) != d_pct or str(pd.get("stat", "")) != "cultivation_speed_pct":
							changed = true
						idx_r = 1
					else:
						for di in d_cnt:
							var pd: Dictionary = prev_a[idx_r]
							if pd.with != d_all[di] or pd.source != "dao_lu" or float(pd.value) != d_pct or str(pd.get("stat", "")) != "cultivation_speed_pct":
								changed = true
								break
							idx_r += 1
					if not changed:
						if m_cnt == 1:
							var pm: Dictionary = prev_a[idx_r]
							if pm.with != m0 or pm.source != "master" or float(pm.value) != m_pct or str(pm.get("stat", "")) != "cultivation_speed_pct":
								changed = true
						else:
							for mi in m_cnt:
								var pm: Dictionary = prev_a[idx_r]
								if pm.with != m_all[mi] or pm.source != "master" or float(pm.value) != m_pct or str(pm.get("stat", "")) != "cultivation_speed_pct":
									changed = true
									break
								idx_r += 1
			if changed:
				var rows: Array = []
				var tie_pct_sum: float = 0.0
				if d_cnt == 1:
					rows.append({"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": d0})
					tie_pct_sum += d_pct
				else:
					for di in d_cnt:
						rows.append({"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": d_all[di]})
						tie_pct_sum += d_pct
				if m_cnt == 1:
					rows.append({"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": m0})
					tie_pct_sum += m_pct
				else:
					for mi in m_cnt:
						rows.append({"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": m_all[mi]})
						tie_pct_sum += m_pct
				p["tie_rows"] = rows
				db.set_s2_tie_cult_pct(spid, tie_pct_sum)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, rows, season)
			holders[pid] = true
	meta["holders"] = holders


static func _rows_touch_artifact_slots(rows: Variant) -> bool:
	if not (rows is Array):
		return false
	for r in rows as Array:
		if r is Dictionary:
			var st: String = str((r as Dictionary).get("stat", ""))
			if st == "artifact_slots" or st == "than_thuc_pct" or st == "than_thuc" or st == "than_hon" or st == "single_artifact":
				return true
	return false


static func _maybe_sync_natal_for_tie_rows(gd: GameData, db: WorldDB, p: Dictionary, spid: String, prev_rows: Variant, new_rows: Variant, season: int) -> void:
	if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
		return
	if int(p.get("realm_index", 0)) < 2 or str(p.get("natal_item_id", "")) == "":
		return
	if _rows_touch_artifact_slots(prev_rows) or _rows_touch_artifact_slots(new_rows):
		BuildGenerator.sync_natal_pause(db, gd, null, spid, season)


## Rule 15a for one person [param p]: their rows from their own hook records, sorted by source then the other person.
static func rows_for(c: Dictionary, db: WorldDB, p: Dictionary) -> Array:
	var rows: Array = []
	if not bool(p.get("alive", false)):
		return rows
	var pid: String = str(p.id)
	var hooks: Array = db.hook_ties_of(pid)
	if hooks.is_empty():
		return rows
	var p_realm: int = int(p.get("realm_index", 0))
	var p_loc: String = str(p.get("location_id", ""))
	var m_pct: float = float(c.master_cult_pct)
	var d_pct: float = float(c.daolu_cult_pct)
	for rec in hooks:
		var pin: Dictionary = rec.get("pin", {})
		var oid: String = Ties._other(rec, pid)
		var o: Dictionary = db.peek_record("people", oid)
		if not bool(o.get("alive", false)):
			continue
		if pin.has("su_do") and str(pin.su_do) == oid and int(o.get("realm_index", 0)) > p_realm:
			rows.append({"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": oid})
		if pin.has("dao_lu") and p_loc != "" and p_loc == str(o.get("location_id", "")):
			rows.append({"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": oid})
	if rows.size() > 1:
		rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			var sx: String = str(x.source)
			var sy: String = str(y.source)
			if sx != sy:
				return sx < sy
			return str(x.with) < str(y.with))
	return rows
