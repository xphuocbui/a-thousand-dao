class_name Inheritance
extends RefCounted
## Who receives a dead NPC's items when no killer is named, and who succeeds them in a sect
## (item-database.md rule 14, user decision 2026-11-13). Reads people records in the WorldDB; changes nothing.
##
## Order: a close relationship (today only master and disciple: the strongest living disciple, else the living master),
## then the sect successor, else nobody (the caller leaves the items Lost at the place of death).
##
## Usage:
## [codeblock]
## var heir: String = Inheritance.heir_of(db, gd, dead)     # "" when the items are Lost
## var next_leader: String = Inheritance.sect_successor(db, gd, dead)
## [/codeblock]


## Builds a one-pass seasonal lookup index `{by_master: {mid: [p]}, by_sect: {sid: [p]}}` over [param living_list].
## Avoids scanning all 5,000+ living people on every NPC death in S2.
static func season_index(living_list: Array) -> Dictionary:
	var by_master := {}
	var by_sect := {}
	for p in living_list:
		if not bool(p.get("alive", false)):
			continue
		var mid: String = str(p.get("master_id", ""))
		if mid != "":
			var ml: Variant = by_master.get(mid)
			if ml == null:
				by_master[mid] = [p]
			else:
				(ml as Array).append(p)
		if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				var sl: Variant = by_sect.get(sid)
				if sl == null:
					by_sect[sid] = [p]
				else:
					(sl as Array).append(p)
	return {"by_master": by_master, "by_sect": by_sect}


## The person who inherits [param dead]'s unbound items when there is no killer, or "".
static func heir_of(db: WorldDB, gd: GameData, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	var dead_id: String = str(dead.id)
	var best_disc: Dictionary = {}
	if inh_idx is Dictionary:
		var discs: Variant = ((inh_idx as Dictionary).by_master as Dictionary).get(dead_id)
		if discs is Array:
			for p in discs as Array:
				if bool(p.get("alive", false)) and str(p.get("master_id", "")) == dead_id:
					if best_disc.is_empty() or _stronger_than(p, best_disc):
						best_disc = p
	else:
		var people: Array = living_list if living_list is Array else db.living()
		for p in people:
			if bool(p.get("alive", false)) and str(p.get("master_id", "")) == dead_id:
				if best_disc.is_empty() or _stronger_than(p, best_disc):
					best_disc = p
	if not best_disc.is_empty():
		return str(best_disc.id)
	var mid: String = str(dead.get("master_id", ""))
	if mid != "":
		var master: Dictionary = db.get_record("people", mid)
		if not master.is_empty() and bool(master.get("alive", false)):
			return str(master.id)
	return sect_successor(db, gd, dead, living_list, inh_idx)


## The living member of [param dead]'s sect who takes their place: the same rank first (highest realm), then the
## nearest rank above, then the nearest rank below (`sects.rank_ladder`). "" when not in a sect or nobody is left.
static func sect_successor(db: WorldDB, gd: GameData, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	var sid: String = str(dead.get("sect_id", ""))
	if sid == "":
		return ""
	var dead_id: String = str(dead.id)
	var ladder: Array = gd.world_gen().sects.rank_ladder
	var people: Array
	if inh_idx is Dictionary:
		var sl: Variant = ((inh_idx as Dictionary).by_sect as Dictionary).get(sid)
		if sl == null:
			return ""
		people = sl as Array
	else:
		people = living_list if living_list is Array else db.living()
	# Single-pass bucketed strongest by rank (the player is never picked: Sects & Missions rule 28).
	var best_by_rank: Dictionary = {}
	var best_any: Dictionary = {}
	for p in people:
		if not bool(p.get("alive", false)) or str(p.get("sect_id", "")) != sid:
			continue
		if str(p.id) == dead_id or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		if best_any.is_empty() or _stronger_than(p, best_any):
			best_any = p
		var rk: String = str(p.get("sect_rank", ""))
		if not best_by_rank.has(rk) or _stronger_than(p, best_by_rank[rk]):
			best_by_rank[rk] = p
	if best_any.is_empty():
		return ""
	var at: int = ladder.find(str(dead.get("sect_rank", "")))
	if at < 0:
		for i in range(ladder.size() - 1, -1, -1):
			var rks: String = str(ladder[i])
			if best_by_rank.has(rks):
				return str(best_by_rank[rks].id)
	else:
		var r0: String = str(ladder[at])
		if best_by_rank.has(r0):
			return str(best_by_rank[r0].id)
		for i in range(at + 1, ladder.size()):
			var ri: String = str(ladder[i])
			if best_by_rank.has(ri):
				return str(best_by_rank[ri].id)
		for i in range(at - 1, -1, -1):
			var rj: String = str(ladder[i])
			if best_by_rank.has(rj):
				return str(best_by_rank[rj].id)
	return str(best_any.id)


## Promotes the living sect successor ([method sect_successor]) when [param dead] was the sect's leader,
## updating the sect record and new leader's rank in [param db]. Returns the new leader's id, or "".
static func settle_sect_leader(gd: GameData, db: WorldDB, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	if gd == null or db == null or dead.is_empty():
		return ""
	var sect: Dictionary = db.get_record("sects", str(dead.get("sect_id", "")))
	if sect.is_empty() or str(sect.get("leader_id", "")) != str(dead.get("id", "")):
		return ""
	var heir: String = sect_successor(db, gd, dead, living_list, inh_idx)
	if heir == "":
		return ""
	var ladder: Array = gd.world_gen().sects.rank_ladder
	sect["leader_id"] = heir
	var heir_rec: Dictionary = db.get_record("people", heir)
	if not heir_rec.is_empty() and not ladder.is_empty():
		heir_rec["sect_rank"] = str(ladder[-1])
	db.mark_s2_dirty(str(dead.get("id", "")))
	db.put("sects", sect)
	return heir


## True when [param a] ranks strictly ahead of [param b] (higher realm, then higher stage, then earlier record id).
static func _stronger_than(a: Dictionary, b: Dictionary) -> bool:
	var ra: int = int(a.realm_index)
	var rb: int = int(b.realm_index)
	if ra != rb:
		return ra > rb
	var sa: int = int(a.get("stage", 0))
	var sb: int = int(b.get("stage", 0))
	if sa != sb:
		return sa > sb
	return _num(a.id) < _num(b.id)


## The highest realm, then stage, then the earlier record id.
static func _strongest(people: Array) -> Dictionary:
	var best: Dictionary = {}
	for p in people:
		if best.is_empty() or _stronger_than(p, best):
			best = p
	return best


## A record id's number ("p123" -> 123), so ties go to the earlier record.
static func _num(record_id: Variant) -> int:
	return str(record_id).substr(1).to_int()
