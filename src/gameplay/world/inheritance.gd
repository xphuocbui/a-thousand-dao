class_name Inheritance
extends RefCounted
## Who receives a dead NPC's items when no killer is named, and who succeeds them in a sect
## (item-database.md rule 14, user decision 2026-11-13). Reads people records in the WorldDB; changes nothing.
##
## Order: living đạo lữ spouse, then strongest living kin, then strongest living disciple, then living master,
## then the sect successor, else nobody (the caller leaves the items Lost at the place of death).
## Hereditary-clan sects (`marriage_policy == "hereditary_clan"`) weight bloodline/kin heirs alongside realm
## when settling a new sect leader.
##
## Usage:
## [codeblock]
## var heir: String = Inheritance.heir_of(db, gd, dead)     # "" when the items are Lost
## var next_leader: String = Inheritance.sect_successor(db, gd, dead)
## [/codeblock]


static func _push_bucket(map: Dictionary, key: String, p: Dictionary) -> void:
	if key == "":
		return
	var arr: Variant = map.get(key)
	if arr == null:
		map[key] = [p]
	else:
		(arr as Array).append(p)


## Builds a one-pass seasonal lookup index `{by_master: {mid: [p]}, by_sect: {sid: [p]}}` over [param living_list].
## Avoids scanning all 5,000+ living people on every NPC death in S2.
static func season_index(living_list: Array) -> Dictionary:
	var by_master := {}
	var by_sect := {}
	for p in living_list:
		if not bool(p.get("alive", false)):
			continue
		_push_bucket(by_master, str(p.get("master_id", "")), p)
		if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			_push_bucket(by_sect, str(p.get("sect_id", "")), p)
	return {"by_master": by_master, "by_sect": by_sect}


## Collects deduplicated kin person IDs linked to [param rec] via pinned [code]"kin"[/code] ties,
## [code]parent_id[/code], or [method WorldDB.children_of].
static func _kin_ids_of(db: WorldDB, rec: Dictionary, pid: String) -> Array:
	var out: Array = []
	var seen := {pid: true}
	for raw_t in db.ties_of(pid):
		if not (raw_t is Dictionary):
			continue
		var trec: Dictionary = raw_t as Dictionary
		if not Dictionary(trec.get("pin", {})).has("kin"):
			continue
		var a_id: String = str(trec.get("a", ""))
		var b_id: String = str(trec.get("b", ""))
		var other_id: String = b_id if a_id == pid else a_id
		if other_id != "" and not seen.has(other_id):
			seen[other_id] = true
			out.append(other_id)
	var par_id: String = str(rec.get("parent_id", ""))
	if par_id != "" and not seen.has(par_id):
		seen[par_id] = true
		out.append(par_id)
	for child_v in db.children_of(pid):
		var cid: String = str(child_v)
		if cid != "" and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	return out


## The person who inherits [param dead]'s unbound items when there is no killer, or "".
## Order: living đạo lữ spouse -> strongest living kin -> strongest living disciple -> living master -> sect successor.
static func heir_of(
	db: WorldDB, gd: GameData, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null
) -> String:
	var dead_id: String = str(dead.id)
	var spouse_id: String = Ties.dao_lu_of(db, dead_id)
	if spouse_id != "" and spouse_id != dead_id:
		var spouse: Dictionary = db.peek_record("people", spouse_id)
		if not spouse.is_empty() and bool(spouse.get("alive", false)) and not bool(spouse.get("is_beast", false)):
			return str(spouse.id)
	var best_kin: Dictionary = {}
	for kid in _kin_ids_of(db, dead, dead_id):
		var krec: Dictionary = db.peek_record("people", str(kid))
		if (
			not krec.is_empty()
			and bool(krec.get("alive", false))
			and not bool(krec.get("is_beast", false))
			and (best_kin.is_empty() or _stronger_than(krec, best_kin))
		):
			best_kin = krec
	if not best_kin.is_empty():
		return str(best_kin.id)
	var best_disc: Dictionary = {}
	var candidates: Variant = (
		((inh_idx as Dictionary).by_master as Dictionary).get(dead_id)
		if inh_idx is Dictionary
		else (living_list if living_list is Array else db.living())
	)
	if candidates is Array:
		for p in candidates as Array:
			if (
				bool(p.get("alive", false))
				and str(p.get("master_id", "")) == dead_id
				and (best_disc.is_empty() or _stronger_than(p, best_disc))
			):
				best_disc = p
	if not best_disc.is_empty():
		return str(best_disc.id)
	var mid: String = str(dead.get("master_id", ""))
	if mid != "":
		var master: Dictionary = db.peek_record("people", mid)
		if not master.is_empty() and bool(master.get("alive", false)):
			return str(master.id)
	return sect_successor(db, gd, dead, living_list, inh_idx)


## The living member of [param dead]'s sect who takes their place: the same rank first (highest realm), then the
## nearest rank above, then the nearest rank below (`sects.rank_ladder`). "" when not in a sect or nobody is left.
static func sect_successor(
	db: WorldDB, gd: GameData, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null
) -> String:
	var sid: String = str(dead.get("sect_id", ""))
	if sid == "":
		return ""
	var dead_id: String = str(dead.id)
	var ladder: Array = gd.world_gen().sects.rank_ladder
	var people: Variant = (
		((inh_idx as Dictionary).by_sect as Dictionary).get(sid)
		if inh_idx is Dictionary
		else (living_list if living_list is Array else db.living())
	)
	if not (people is Array):
		return ""
	var best_by_rank := {}
	var best_any := {}
	for p in people as Array:
		if (
			not bool(p.get("alive", false))
			or str(p.get("sect_id", "")) != sid
			or str(p.id) == dead_id
			or bool(p.get("is_beast", false))
			or bool(p.get("is_player", false))
		):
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
			if best_by_rank.has(str(ladder[i])):
				return str(best_by_rank[str(ladder[i])].id)
	else:
		if best_by_rank.has(str(ladder[at])):
			return str(best_by_rank[str(ladder[at])].id)
		for i in range(at + 1, ladder.size()):
			if best_by_rank.has(str(ladder[i])):
				return str(best_by_rank[str(ladder[i])].id)
		for i in range(at - 1, -1, -1):
			if best_by_rank.has(str(ladder[i])):
				return str(best_by_rank[str(ladder[i])].id)
	return str(best_any.id)


## Picks the successor of a [code]hereditary_clan[/code] sect leader, weighting living bloodline/[code]kin[/code]
## heirs (+1 effective realm tier and tie-break preference) alongside cultivation realm. Falls back to
## [method sect_successor] when no living kin remain inside the sect.
static func _hereditary_clan_successor(
	db: WorldDB, gd: GameData, dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null
) -> String:
	var sid: String = str(dead.get("sect_id", ""))
	if sid == "":
		return ""
	var dead_id: String = str(dead.id)
	var people: Variant = (
		((inh_idx as Dictionary).by_sect as Dictionary).get(sid)
		if inh_idx is Dictionary
		else (living_list if living_list is Array else db.living())
	)
	if not (people is Array):
		return ""
	var kin_set := {}
	for kid in _kin_ids_of(db, dead, dead_id):
		kin_set[str(kid)] = true
	var best_kin: Dictionary = {}
	var best_other: Dictionary = {}
	for p in people as Array:
		if (
			not bool(p.get("alive", false))
			or str(p.get("sect_id", "")) != sid
			or str(p.id) == dead_id
			or bool(p.get("is_beast", false))
			or bool(p.get("is_player", false))
		):
			continue
		var pid: String = str(p.id)
		var is_kin: bool = kin_set.has(pid) or str(p.get("parent_id", "")) == dead_id
		if is_kin:
			if best_kin.is_empty() or _stronger_than(p, best_kin):
				best_kin = p
		elif best_other.is_empty() or _stronger_than(p, best_other):
			best_other = p
	if best_kin.is_empty():
		return sect_successor(db, gd, dead, living_list, inh_idx)
	if best_other.is_empty():
		return str(best_kin.id)
	var kin_eff_realm: int = int(best_kin.get("realm_index", 0)) + _hereditary_clan_kin_realm_bonus(gd)
	var other_realm: int = int(best_other.get("realm_index", 0))
	if kin_eff_realm >= other_realm:
		return str(best_kin.id)
	return sect_successor(db, gd, dead, living_list, inh_idx)


static func _hereditary_clan_kin_realm_bonus(gd: GameData) -> int:
	if gd != null and gd.registry != null and gd.registry.has_file("sects_members"):
		var cfg: Dictionary = gd.file("sects_members")
		var pol: Dictionary = Dictionary(cfg.get("politics", {}))
		if pol.has("hereditary_clan_kin_realm_bonus"):
			return int(pol.get("hereditary_clan_kin_realm_bonus", 1))
		var suc: Dictionary = Dictionary(cfg.get("succession", {}))
		if suc.has("hereditary_clan_kin_realm_bonus"):
			return int(suc.get("hereditary_clan_kin_realm_bonus", 1))
	return 1


## Returns the data-driven Rule 28 head succession config from `sects_members.json["succession"]`.
static func succession_config(gd: GameData) -> Dictionary:
	var fallback := {
		"min_rank": "truong_lao",
		"min_realm_great": 3,
		"min_realm_minor": 2,
		"min_standing": 60.0,
		"min_contribution": 1500,
		"trial_contribution_cost": 1500,
		"opportunity_seasons": 4,
	}
	if gd != null and gd.registry != null and gd.registry.has_file("sects_members"):
		var raw: Variant = gd.file("sects_members").get("succession", null)
		if raw is Dictionary:
			var out: Dictionary = fallback.duplicate()
			for k in (raw as Dictionary).keys():
				out[k] = (raw as Dictionary)[k]
			return out
	return fallback


## Finds the living player Elder inside [param sect] who satisfies Rule 28 head-succession eligibility
## (rank, realm floor, and standing threshold), or `{}` if none qualifies.
static func find_eligible_player_successor(
	db: WorldDB, gd: GameData, sect: Dictionary, exclude_id: String = "", living_list: Variant = null
) -> Dictionary:
	if db == null or sect.is_empty():
		return {}
	var sid: String = str(sect.get("id", ""))
	if sid == "" or str(sect.get("status", "active")) != "active":
		return {}
	var scfg: Dictionary = succession_config(gd)
	var req_rank: String = str(scfg.get("min_rank", "truong_lao"))
	var min_realm: int = (
		int(scfg.get("min_realm_great", 3))
		if str(sect.get("kind", "")) == "great"
		else int(scfg.get("min_realm_minor", 2))
	)
	var min_standing: float = float(scfg.get("min_standing", 60.0))
	var people: Array = living_list as Array if living_list is Array else db.living()
	for raw_p in people:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("is_player", false)) or not bool(p.get("alive", false)):
			continue
		if str(p.get("sect_id", "")) != sid:
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_id:
			continue
		if SectMembers.canonical_ladder_rank(str(p.get("sect_rank", ""))) != req_rank:
			continue
		if int(p.get("realm_index", 0)) < min_realm:
			continue
		if gd != null and p.has("linh_can"):
			var raw_lc: Variant = p.get("linh_can", null)
			var lc: LinhCan = null
			if raw_lc is LinhCan:
				lc = raw_lc as LinhCan
			elif raw_lc is Dictionary:
				lc = LinhCan.from_dict(raw_lc as Dictionary)
			if not SectAdmission.admits_head(gd, sect, lc):
				continue
		var st_rec: Dictionary = db.peek_record("standing", "%s:%s" % [sid, pid])
		if bool(st_rec.get("expelled_from_sect", false)):
			continue
		if float(st_rec.get("standing", 0.0)) < min_standing:
			continue
		return p
	return {}


## Records a pending opt-in Rule 28 Head Succession Opportunity on [param sect] when an eligible player
## Elder belongs to the sect whose head died or retired. Returns the recorded opportunity dict, or `{}`.
static func record_head_succession_opportunity(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	prev_leader_id: String,
	contender_id: String = "",
	reason: String = "head_died",
	season_idx: int = -1,
	living_list: Variant = null
) -> Dictionary:
	var elig_player: Dictionary = find_eligible_player_successor(db, gd, sect, prev_leader_id, living_list)
	if elig_player.is_empty():
		return {}
	var scfg: Dictionary = succession_config(gd)
	var opp_seasons: int = maxi(1, int(scfg.get("opportunity_seasons", 4)))
	var opp := {
		"sect_id": str(sect.get("id", "")),
		"player_id": str(elig_player.get("id", "")),
		"previous_leader_id": prev_leader_id,
		"contender_id": contender_id,
		"reason": reason,
		"opened_season": season_idx,
		"expires_season": (season_idx + opp_seasons) if season_idx >= 0 else -1,
		"status": "open",
	}
	sect["pending_head_succession"] = opp
	return opp


## Promotes the living NPC sect successor ([method sect_successor], or bloodline-weighted kin for
## [code]hereditary_clan[/code] sects) when [param dead] was the sect's leader, updating the sect record
## and new leader's rank in [param db]. Also records a pending opt-in Rule 28 Head Succession Opportunity
## on the sect record when an eligible player Elder is present instead of silently skipping `is_player`.
## Returns the new NPC leader's id, or "".
static func settle_sect_leader(
	gd: GameData,
	db: WorldDB,
	dead: Dictionary,
	living_list: Variant = null,
	inh_idx: Variant = null,
	season_idx: int = -1
) -> String:
	if gd == null or db == null or dead.is_empty():
		return ""
	var sect: Dictionary = db.get_record("sects", str(dead.get("sect_id", "")))
	if sect.is_empty() or str(sect.get("leader_id", "")) != str(dead.get("id", "")):
		return ""
	var is_hereditary: bool = str(sect.get("marriage_policy", "")).strip_edges().to_lower() == "hereditary_clan"
	var heir: String = (
		_hereditary_clan_successor(db, gd, dead, living_list, inh_idx)
		if is_hereditary
		else sect_successor(db, gd, dead, living_list, inh_idx)
	)
	var opp: Dictionary = record_head_succession_opportunity(
		gd, db, sect, str(dead.get("id", "")), heir, "head_died", season_idx, living_list
	)
	if heir == "":
		sect["leader_id"] = ""
		db.mark_s2_dirty(str(dead.get("id", "")))
		db.put("sects", sect)
		return ""
	var ladder: Array = gd.world_gen().sects.rank_ladder
	sect["leader_id"] = heir
	var heir_rec: Dictionary = db.get_record("people", heir)
	if not heir_rec.is_empty() and not ladder.is_empty():
		heir_rec["sect_rank"] = str(ladder[-1])
	db.mark_s2_dirty(str(dead.get("id", "")))
	db.put("sects", sect)
	return heir


static func _stronger_than(a: Dictionary, b: Dictionary) -> bool:
	var ra: int = int(a.realm_index)
	var rb: int = int(b.realm_index)
	if ra != rb:
		return ra > rb
	var sa: int = int(a.get("stage", 0))
	var sb: int = int(b.get("stage", 0))
	if sa != sb:
		return sa > sb
	return str(a.id).substr(1).to_int() < str(b.id).substr(1).to_int()
