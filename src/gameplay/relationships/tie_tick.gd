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

## The last run's timings in microseconds (S8b whole, and its hook pass), for AC-NR-31's measurement.
static var last_us: Array = [0, 0]
## The last hook pass's counts: [people marked, people recomputed] (observation for AC-NR-31).
static var last_counts: Array = [0, 0, 0]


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
	var passed := {}
	for did in _sort_ids(dead_set.keys()):
		if not passed.has(did):
			passed[did] = true
			news.append_array(_inherit(gd, db, dead_set[did], dead_set, season, touched))
	var live: Array = []
	var has_dead: bool = not dead_set.is_empty()
	for it in items:
		if str(it.kind) != "death" and (not has_dead or not _names_dead(it, dead_set)):
			live.append(it)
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
	for it in live:
		if str(it.kind) == "notability" and not Ties.notable(gd, db, str(it.pid)):
			_evict_to_limit(gd, db, str(it.pid), season)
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
			var pk: String = str(it.pk)
			var a_id: String = str(it.a)
			var b_id: String = str(it.b)
			var authored: bool = bool(it.get("authored", false))
			var pin_res: Dictionary
			if pk == "dao_lu":
				var pin_opts: Dictionary = (
					Dictionary(it.get("opts", {})).duplicate(false) if it.get("opts", null) is Dictionary else {}
				)
				if it.has("allow_taboo") and not pin_opts.has("allow_taboo"):
					pin_opts["allow_taboo"] = bool(it.get("allow_taboo", false))
				if it.has("allow_vow_override") and not pin_opts.has("allow_vow_override"):
					pin_opts["allow_vow_override"] = bool(it.get("allow_vow_override", false))
				pin_res = Ties.pin_dao_lu(gd, db, a_id, b_id, season, authored, pin_opts)
			else:
				pin_res = Ties.add_pinned(gd, db, a_id, b_id, pk, season, authored)
			if bool(pin_res.get("ok", false)):
				touched[a_id] = true
				touched[b_id] = true
	for it in later:
		_apply(gd, db, it, season, touched)
	for pid in _sort_ids(touched.keys()):
		harden(gd, db, str(pid), season)
	var t_hook: int = Time.get_ticks_usec()
	hook_pass(gd, db, season)
	last_us = [Time.get_ticks_usec() - t_run, Time.get_ticks_usec() - t_hook]
	return news


static func _id_key(s: String) -> int:
	var sub: String = s.substr(1) if s.length() > 1 else ""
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
	pairs.sort_custom(
		func(a: Array, b: Array) -> bool:
			return int(a[0]) < int(b[0]) if int(a[0]) != int(b[0]) else str(a[1]) < str(b[1])
	)
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = pairs[i][1]
	return out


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
	return (
		not rec.is_empty()
		and str(rec.get("soft", {}).get("kind", "")) == str(it.sk)
		and Ties.soft_s(c, rec, str(it.holder), season) > 0
	)


static func _apply(gd: GameData, db: WorldDB, it: Dictionary, season: int, touched: Dictionary) -> void:
	if str(it.kind) == "debt":
		Ties.write_debt(gd, db, str(it.debtor), str(it.creditor), int(it.delta), season, {"cause": it.get("cause", {})})
		touched[str(it.debtor)] = true
		touched[str(it.creditor)] = true
	else:
		Ties.write_soft(
			gd,
			db,
			str(it.holder),
			str(it.other),
			str(it.sk),
			int(it.delta),
			season,
			{"deed": bool(it.get("deed", false)), "cause": it.get("cause", {})}
		)
		touched[str(it.holder)] = true
		touched[str(it.other)] = true


static func _betray(gd: GameData, db: WorldDB, it: Dictionary, season: int, touched: Dictionary) -> void:
	var a: String = str(it.betrayed)
	var b: String = str(it.betrayer)
	var rec: Dictionary = db.tie_between(a, b)
	touched[a] = true
	touched[b] = true
	if not rec.is_empty():
		var updated: Dictionary = rec.duplicate(false)
		var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
		var bet_cause: Dictionary = it.get("cause", {"kind": "betrayal"}) as Dictionary
		var bet_cause_out: Dictionary = bet_cause.duplicate(false)
		bet_cause_out["betrayer"] = b
		bet_cause_out["betrayed"] = a
		for k in ["ket_nghia", "dao_lu", "su_do"]:
			if new_pin.has(k):
				Ties.end_part(db, rec, k, "betrayed", season, bet_cause_out)
			new_pin.erase(k)
		updated["pin"] = new_pin
		updated["favour"] = ""
		db.put(Ties.TABLE, updated)
	Ties.write_soft(
		gd,
		db,
		a,
		b,
		"enmity",
		int(it.get("delta", Ties.cfg(gd).delta.betrayal_enmity)),
		season,
		{"deed": true, "cause": it.get("cause", {"kind": "betrayal"})}
	)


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
		rec["soft"] = {
			"kind": "friend",
			"s": maxi(cur, 100 * int(c.delta.repay_friend)),
			"set": season,
			"cause": soft.get("cause", {"kind": "rescue"})
		}
	db.put(Ties.TABLE, rec)
	touched[str(it.debtor)] = true
	touched[str(it.creditor)] = true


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
	cands.sort_custom(
		func(x, y): return x[0] < y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and str(x[2]) < str(y[2]))))
	)
	for i in extra:
		Ties.end_record(gd, db, cands[i][3], "evicted", season)


## Rule 11: every enmity [param pid] holds (or is held at) whose current strength reaches feud_threshold becomes a
## pinned blood feud on the same record, that direction only.
static func harden(gd: GameData, db: WorldDB, pid: String, season: int) -> void:
	var tie_ix: Dictionary = db.tie_index_view()
	var bucket_v: Variant = tie_ix.get(pid, null)
	if not (bucket_v is Dictionary) or (bucket_v as Dictionary).is_empty():
		return
	var ties_tbl: Dictionary = db.table_view(Ties.TABLE)
	var has_enmity: bool = false
	for rid in bucket_v as Dictionary:
		var rv: Variant = ties_tbl.get(rid, null)
		if rv is Dictionary:
			var sv: Variant = (rv as Dictionary).get("soft", null)
			if sv is Dictionary and (sv as Dictionary).get("kind", "") == "enmity":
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
				var target: String = Ties._other(rec, str(h))
				Ties.set_feud(
					gd,
					db,
					str(h),
					target,
					season,
					{"inherited": false, "generation": 0, "cause": soft.dir[h].get("cause", {})}
				)
				rec = db.tie_between(str(h), target)
				soft = rec.get("soft", {})
				if str(soft.get("kind", "")) != "enmity":
					break


## The dead person's close ties (kin, master, disciples, kết nghĩa, đạo lữ) by kind, and their records.
static func close_ties(db: WorldDB, did: String) -> Dictionary:
	return _close(db, did)


static func _close(db: WorldDB, did: String, ties_opt: Variant = null) -> Dictionary:
	var out := {"dao_lu": [], "master": [], "kin": [], "ket_nghia": [], "disciples": [], "all": []}
	for rec in ties_opt as Array if ties_opt is Array else db.ties_of(did):
		var o: String = Ties._other(rec, did)
		var pin: Dictionary = rec.get("pin", {})
		var close: bool = false
		if pin.has("dao_lu"):
			out.dao_lu.append(o)
			close = true
		if pin.has("su_do"):
			(out.disciples if str(pin.su_do) == did else out.master).append(o)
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
		pairs[i] = [int(db.peek_record("people", s).get("born_year", 0)), _id_key(s), s]
	pairs.sort_custom(
		func(x: Array, y: Array) -> bool:
			if int(x[0]) != int(y[0]):
				return int(x[0]) < int(y[0])
			return int(x[1]) < int(y[1]) if int(x[1]) != int(y[1]) else str(x[2]) < str(y[2])
	)
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = pairs[i][2]
	return out


static func _children(db: WorldDB, did: String) -> Array:
	return _eldest_first(db, db.children_of(did))


static func _uniq_add(lst: Array, ids: Array, struck: Dictionary, n: int) -> void:
	for x in ids:
		if lst.size() >= n:
			return
		var sx: String = str(x)
		if not struck.has(sx) and not lst.has(sx):
			lst.append(sx)


static func _live_rec(db: WorldDB, rec: Dictionary) -> bool:
	var rid: String = str(rec.get("id", ""))
	return rid == "" or db.has_record(Ties.TABLE, rid)


static func _inherit(
	gd: GameData, db: WorldDB, death: Dictionary, dead_set: Dictionary, season: int, touched: Dictionary
) -> Array:
	var c: Dictionary = Ties.cfg(gd)
	var did: String = str(death.dead)
	var killer: String = str(death.get("killer", ""))
	var known: bool = killer != "" and bool(death.get("known", true)) and not dead_set.has(killer)
	var payload := {
		"dead": did,
		"killer": killer if known else "",
		"place": str(death.get("place", "")),
		"cause": str(death.get("cause", "")),
		"season": season,
		"event": str(death.get("event", ""))
	}
	var dead_ties: Array = db.ties_of(did)
	var close: Dictionary = _close(db, did, dead_ties)
	var children: Array = _children(db, did)
	var disciples: Array = _eldest_first(db, close.disciples)
	var nf: int = int(c.inherit_feud_max)
	var nm: int = int(c.mourner_max)
	var other_kin: Array = close.kin.filter(func(x): return not children.has(x))
	var mourn_order: Array = (
		Array(close.dao_lu)
		+ Array(close.master)
		+ children
		+ _eldest_first(db, other_kin)
		+ Array(close.ket_nghia)
		+ disciples
	)
	var base_struck := {did: true}
	for x in dead_set:
		base_struck[str(x)] = true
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
			av.sort_custom(
				func(x: Array, y: Array) -> bool:
					if int(x[0]) != int(y[0]):
						return int(x[0]) > int(y[0])
					return int(x[1]) < int(y[1]) if int(x[1]) != int(y[1]) else str(x[2]) < str(y[2])
			)
		var avengers: Array = av.map(func(ae): return ae[2])
		var heirs: Array = []
		_uniq_add(heirs, avengers, struck, nf)
		_uniq_add(heirs, children, struck, nf)
		_uniq_add(heirs, disciples, struck, nf)
		var taken: Dictionary = struck.duplicate()
		for h in heirs:
			var own: bool = avengers.has(h)
			Ties.set_feud(
				gd,
				db,
				h,
				killer,
				season,
				{
					"inherited": not own,
					"generation": 0,
					"cause": {"kind": "kill" if own else "inherited", "death": payload}
				}
			)
			touched[h] = true
			taken[h] = true
		var mourners: Array = []
		_uniq_add(mourners, mourn_order, taken, nm)
		for m in mourners:
			Ties.write_soft(
				gd,
				db,
				m,
				killer,
				"enmity",
				int(c.inherit_enmity),
				season,
				{"floor": true, "outside_cap": true, "cause": {"kind": "inherited", "death": payload}}
			)
			touched[m] = true
		touched[killer] = true
	for rec in dead_ties:
		if not _live_rec(db, rec):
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
		var gen: int = int(fd.get("generation", 0)) + 1
		var cause := {
			"kind": "inherited",
			"death": payload,
			"origin": fd.get("cause", {}).get("origin", fd.get("cause", {}).get("death", payload)),
			"generation": gen
		}
		var taken2: Dictionary = struck2.duplicate()
		for h in heirs2:
			if bool(fd.get("inherited", false)):
				Ties.write_soft(
					gd,
					db,
					h,
					target,
					"enmity",
					int(c.inherit_enmity),
					season,
					{"floor": true, "outside_cap": true, "cause": cause}
				)
			else:
				Ties.set_feud(gd, db, h, target, season, {"inherited": true, "generation": gen, "cause": cause})
			touched[h] = true
			taken2[h] = true
		var mourners2: Array = []
		_uniq_add(mourners2, mourn_order, taken2, nm)
		for m in mourners2:
			Ties.write_soft(
				gd,
				db,
				m,
				target,
				"enmity",
				int(c.inherit_enmity),
				season,
				{"floor": true, "outside_cap": true, "cause": cause}
			)
			touched[m] = true
		touched[target] = true
	for rec in dead_ties:
		if not _live_rec(db, rec):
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
			Ties.write_debt(
				gd,
				db,
				debtor,
				h,
				int(s / 100),
				season,
				{"floor": true, "cause": {"kind": "inherited", "death": payload}}
			)
			touched[h] = true
		touched[debtor] = true
	for rec in dead_ties:
		if not _live_rec(db, rec):
			continue
		var o: String = Ties._other(rec, did)
		touched[o] = true
		var reason: String = "partner_died"
		var held: bool = (
			Dictionary(rec.get("feud", {})).has(o)
			or (str(rec.get("soft", {}).get("kind", "")) == "enmity" and Ties.soft_s(c, rec, o, season) > 0)
		)
		if held:
			reason = (
				("avenged" if (killer == o or _hates(gd, db, killer, did, season)) else "slain")
				if known
				else "target_died"
			)
		elif Dictionary(rec.get("feud", {})).has(did) and dead_set.has(o):
			var od: Dictionary = dead_set[o]
			var o_known: bool = (
				str(od.get("killer", "")) != "" and bool(od.get("known", true)) and not dead_set.has(str(od.killer))
			)
			reason = ("avenged" if str(od.killer) == did else "slain") if o_known else "target_died"
		elif Dictionary(rec.get("feud", {})).has(did):
			reason = "holder_died"
		Ties.end_record(gd, db, rec, reason, season, payload)
	return []


static func _hates(gd: GameData, db: WorldDB, who: String, target: String, season: int) -> bool:
	var r: Dictionary = db.tie_between(who, target)
	if r.is_empty():
		return false
	return (
		Dictionary(r.get("feud", {})).has(who)
		or (str(r.get("soft", {}).get("kind", "")) == "enmity" and Ties.soft_s(Ties.cfg(gd), r, who, season) > 0)
	)


static func _rows_match(
	prev_rows: Variant, d_list: PackedStringArray, m_list: PackedStringArray, d_pct: float, m_pct: float
) -> bool:
	if not (prev_rows is Array):
		return false
	var pa: Array = prev_rows as Array
	if pa.size() != d_list.size() + m_list.size():
		return false
	var idx: int = 0
	for id in d_list:
		var r: Dictionary = pa[idx]
		if (
			r.with != id
			or r.source != "dao_lu"
			or float(r.value) != d_pct
			or str(r.get("stat", "")) != "cultivation_speed_pct"
		):
			return false
		idx += 1
	for id in m_list:
		var r: Dictionary = pa[idx]
		if (
			r.with != id
			or r.source != "master"
			or float(r.value) != m_pct
			or str(r.get("stat", "")) != "cultivation_speed_pct"
		):
			return false
		idx += 1
	return true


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
	var hook_map: Dictionary = db.hook_ties_dict_view()
	var holders: Dictionary = meta.get("holders", {})
	var people_tbl: Dictionary = db.table_view("people")
	var marked: Array = db.take_hook_dirty()
	last_counts = [marked.size(), 0, 0]
	var is_full: bool = full or not bool(meta.get("inc", false))
	var k_slice: int = maxi(1, int(c.get("hook_slice_k", 8)))
	var m_pct: float = float(c.master_cult_pct)
	var d_pct: float = float(c.daolu_cult_pct)

	var nat_hp: Dictionary = WorldSimBackend.run_tie_hook_pass(
		hook_map,
		db.hook_ties_by_person_view(),
		people_tbl,
		db.table_view("places"),
		holders,
		marked,
		season,
		k_slice,
		is_full,
		d_pct,
		m_pct
	)
	if not nat_hp.is_empty():
		if is_full:
			meta["inc"] = true
		last_counts[1] = int(nat_hp["todo_count"])
		var ch_pids: PackedStringArray = nat_hp["changed_pids"] as PackedStringArray
		var ch_pcts: PackedFloat64Array = nat_hp["changed_pcts"] as PackedFloat64Array
		for ci in ch_pids.size():
			db.set_s2_tie_cult_pct(ch_pids[ci], ch_pcts[ci])
		var nat_pids: PackedStringArray = nat_hp["natal_pids"] as PackedStringArray
		if not nat_pids.is_empty():
			var nat_prev: Array = nat_hp["natal_prev"] as Array
			var nat_next: Array = nat_hp["natal_next"] as Array
			for ni in nat_pids.size():
				var npid: String = nat_pids[ni]
				var np_v: Variant = people_tbl.get(npid, null)
				if np_v is Dictionary:
					_maybe_sync_natal_for_tie_rows(gd, db, np_v as Dictionary, npid, nat_prev[ni], nat_next[ni], season)
		var co_pids: PackedStringArray = nat_hp["co_reside_pids"] as PackedStringArray
		if not co_pids.is_empty():
			var todo_co: Dictionary = {}
			for cpid in co_pids:
				todo_co[cpid] = true
			for pid in todo_co:
				var spid: String = pid as String
				var pv: Variant = people_tbl.get(spid, null)
				if not (pv is Dictionary):
					holders.erase(pid)
					continue
				var p: Dictionary = pv as Dictionary
				var prev_rows: Variant = p.get("tie_rows", null)
				var p_hooks: Dictionary = db.hook_ties_view_of(spid)
				var p_realm: int = int(p.get("realm_index", 0))
				var p_loc: String = str(p.get("location_id", ""))
				if p.has("co_residing_with"):
					var co_with: String = str(p["co_residing_with"])
					if co_with != "":
						var partner_v: Variant = people_tbl.get(co_with, null)
						if partner_v is Dictionary:
							var partner: Dictionary = partner_v as Dictionary
							var partner_home: String = str(partner.get("home_id", ""))
							if (
								bool(partner.get("alive", false))
								and partner_home != ""
								and p_loc != partner_home
								and Ties.has_pin(db, spid, co_with, "dao_lu")
								and db.has_record("places", partner_home)
							):
								NpcTravelResolver.clear_travel(db, spid)
								var p_mut: Dictionary = db.get_record("people", spid)
								p_mut["home_id"] = partner_home
								p_mut["location_id"] = partner_home
								db.put("people", p_mut)
								p = people_tbl[spid] as Dictionary
								p_loc = partner_home
				var d_all_c := PackedStringArray()
				var m_all_c := PackedStringArray()
				for rid_h in p_hooks:
					var rec: Dictionary = p_hooks[rid_h] as Dictionary
					var pin: Dictionary = rec["pin"] as Dictionary
					var ra: String = str(rec["a"])
					var oid: String = str(rec["b"]) if ra == spid else ra
					var want_m: bool = pin.has("su_do") and str(pin["su_do"]) == oid
					var want_d: bool = p_loc != "" and pin.has("dao_lu")
					if not want_m and not want_d:
						continue
					var ov: Variant = people_tbl.get(oid, null)
					if not (ov is Dictionary) or not bool((ov as Dictionary).get("alive", false)):
						continue
					var o: Dictionary = ov as Dictionary
					if want_m and int(o.get("realm_index", 0)) > p_realm:
						m_all_c.append(oid)
					if want_d and p_loc == str(o.get("location_id", "")):
						d_all_c.append(oid)
				if d_all_c.is_empty() and m_all_c.is_empty():
					if prev_rows != null:
						p.erase("tie_rows")
						db.set_s2_tie_cult_pct(spid, 0.0)
						_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, null, season)
					holders.erase(pid)
				else:
					if d_all_c.size() > 1:
						d_all_c.sort()
					if m_all_c.size() > 1:
						m_all_c.sort()
					if not _rows_match(prev_rows, d_all_c, m_all_c, d_pct, m_pct):
						var rows_c: Array = []
						for id in d_all_c:
							rows_c.append({"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": id})
						for id in m_all_c:
							rows_c.append({"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": id})
						p["tie_rows"] = rows_c
						db.set_s2_tie_cult_pct(spid, d_pct * float(d_all_c.size()) + m_pct * float(m_all_c.size()))
						_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, rows_c, season)
					holders[pid] = true
		meta["holders"] = holders
		return

	var todo := {}
	for pid in marked:
		var spid: String = pid as String if pid is String else str(pid)
		var hmap_m: Dictionary = db.hook_ties_view_of(spid)
		if hmap_m.is_empty():
			if holders.has(spid):
				todo[spid] = true
			else:
				var pm_v: Variant = people_tbl.get(spid, null)
				if pm_v is Dictionary and (pm_v as Dictionary).has("tie_rows"):
					todo[spid] = true
			continue
		todo[spid] = true
		for rid_m in hmap_m:
			var rec_m: Dictionary = hmap_m[rid_m] as Dictionary
			var ma: String = str(rec_m["a"])
			todo[str(rec_m["b"]) if ma == spid else ma] = true
	if is_full:
		for pid in holders:
			todo[str(pid)] = true
		for rid_h in hook_map:
			var rec: Dictionary = hook_map[rid_h] as Dictionary
			todo[str(rec["a"])] = true
			todo[str(rec["b"])] = true
		meta["inc"] = true
	else:
		var k: int = k_slice
		var rem: int = posmod(season, k)
		var hi_idx: int = 0
		for rid_h in hook_map:
			if (hi_idx % k) == rem:
				var hrec: Dictionary = hook_map[rid_h] as Dictionary
				todo[str(hrec["a"])] = true
				todo[str(hrec["b"])] = true
			hi_idx += 1
	last_counts[1] = todo.size()
	for pid in todo:
		var spid: String = pid as String if pid is String else str(pid)
		var pv: Variant = people_tbl.get(spid, null)
		if not (pv is Dictionary):
			holders.erase(pid)
			continue
		var p: Dictionary = pv as Dictionary
		var prev_rows: Variant = p.get("tie_rows", null)
		var p_alive: bool = bool(p.get("alive", false))
		var p_hooks: Dictionary = db.hook_ties_view_of(spid) if p_alive else {}
		if p_hooks.is_empty():
			if prev_rows != null:
				p.erase("tie_rows")
				db.set_s2_tie_cult_pct(spid, 0.0)
				if p_alive:
					_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, null, season)
			holders.erase(pid)
			continue
		var p_realm: int = int(p.get("realm_index", 0))
		var p_loc: String = str(p.get("location_id", ""))
		# Keep co-residing `dao_lu` anchored to their partner's abode unless dead/abducted/at war.
		if p.has("co_residing_with"):
			var co_with: String = str(p["co_residing_with"])
			if co_with != "":
				var partner_v: Variant = people_tbl.get(co_with, null)
				if partner_v is Dictionary:
					var partner: Dictionary = partner_v as Dictionary
					var partner_home: String = str(partner.get("home_id", ""))
					if (
						bool(partner.get("alive", false))
						and partner_home != ""
						and p_loc != partner_home
						and Ties.has_pin(db, spid, co_with, "dao_lu")
						and db.has_record("places", partner_home)
					):
						NpcTravelResolver.clear_travel(db, spid)
						var p_mut: Dictionary = db.get_record("people", spid)
						p_mut["home_id"] = partner_home
						p_mut["location_id"] = partner_home
						db.put("people", p_mut)
						p_loc = partner_home
		var d_all := PackedStringArray()
		var m_all := PackedStringArray()
		for rid_h in p_hooks:
			var rec: Dictionary = p_hooks[rid_h] as Dictionary
			var pin: Dictionary = rec["pin"] as Dictionary
			var ra: String = str(rec["a"])
			var oid: String = str(rec["b"]) if ra == spid else ra
			var want_m: bool = pin.has("su_do") and str(pin["su_do"]) == oid
			var want_d: bool = p_loc != "" and pin.has("dao_lu")
			if not want_m and not want_d:
				continue
			var ov: Variant = people_tbl.get(oid, null)
			if not (ov is Dictionary) or not bool((ov as Dictionary).get("alive", false)):
				continue
			var o: Dictionary = ov as Dictionary
			if want_m and int(o.get("realm_index", 0)) > p_realm:
				m_all.append(oid)
			if want_d and p_loc == str(o.get("location_id", "")):
				d_all.append(oid)
		if d_all.is_empty() and m_all.is_empty():
			if prev_rows != null:
				p.erase("tie_rows")
				db.set_s2_tie_cult_pct(spid, 0.0)
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, null, season)
			holders.erase(pid)
		else:
			if d_all.size() > 1:
				d_all.sort()
			if m_all.size() > 1:
				m_all.sort()
			if not _rows_match(prev_rows, d_all, m_all, d_pct, m_pct):
				var rows: Array = []
				for id in d_all:
					rows.append({"stat": "cultivation_speed_pct", "value": d_pct, "source": "dao_lu", "with": id})
				for id in m_all:
					rows.append({"stat": "cultivation_speed_pct", "value": m_pct, "source": "master", "with": id})
				p["tie_rows"] = rows
				db.set_s2_tie_cult_pct(spid, d_pct * float(d_all.size()) + m_pct * float(m_all.size()))
				_maybe_sync_natal_for_tie_rows(gd, db, p, spid, prev_rows, rows, season)
			holders[pid] = true
	meta["holders"] = holders


static func _rows_touch_artifact_slots(rows: Variant) -> bool:
	if not (rows is Array):
		return false
	for r in rows as Array:
		if (
			r is Dictionary
			and (
				str((r as Dictionary).get("stat", ""))
				in ["artifact_slots", "than_thuc_pct", "than_thuc", "than_hon", "single_artifact"]
			)
		):
			return true
	return false


static func _maybe_sync_natal_for_tie_rows(
	gd: GameData, db: WorldDB, p: Dictionary, spid: String, prev_rows: Variant, new_rows: Variant, season: int
) -> void:
	if (
		bool(p.get("is_player", false))
		or bool(p.get("is_beast", false))
		or int(p.get("realm_index", 0)) < 2
		or str(p.get("natal_item_id", "")) == ""
	):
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
		rows.sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				return str(x.source) < str(y.source) if str(x.source) != str(y.source) else str(x.with) < str(y.with)
		)
	return rows
