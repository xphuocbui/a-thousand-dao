class_name Diagrams
extends RefCounted
## Formations Part I: combat formation diagrams (trận đồ; design/gdd/formations.md rules 1-12, Formulas F1-F4, F6).
## A diagram replaces Combat's plain row of art slots: N nodes, each an art slot with a polarity (+ positive,
## - negative, ? conditioned) and one rule, and links (adjacency, or a directed feed that takes seconds off a cooling
## target's timer). Data: crafting_diagrams.json (constants; the catalogue is the user's to author, empty until then).
##
## A diagram record: {id, grade (0-4), nodes: [{polarity, rule, node_score}], links: [{kind: "feed", from, to,
## seconds} | {kind: "adj", a, b}], reserve_share, realm_min, skill_min, source ("taught" | "crafted")}. Node and link
## indices are 1-based. A node rule: {type: "mod", key: art_speed_pct | art_cost_pct | damage_pct, value, scope:
## [tags]}, {type: "gate", cond: {read, op, value}} (Combat's guard vocabulary), or {type: "adj_mod", key, value, tag}
## (+value while a linked node's art carries the tag).
##
## Usage:
## [codeblock]
## var s: float = Diagrams.strength(gd, 2, 3, 20.0)                  # F1: 2.44
## var lay: int = Diagrams.fuel(gd, 5, 2, 3, 2)                       # F2: 288 at Core Formation
## var lines: Array = Diagrams.apply(gd, profile, diagram, ["a", "b"], s, 1.0)   # compiles it into the loadout
## [/codeblock]

const FILE := "crafting_diagrams"
const TEACH_FILE := "sects_teaching"
const RANKS := ["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"]
const _RANK_ALIASES := {
	"chap_su": "noi_mon",
	"chan_truyen": "noi_mon",
	"thai_thuong": "truong_lao",
	"retired_head": "truong_lao",
	"war_marshal": "truong_lao",
	"former_officer": "truong_lao",
	"founder": "tong_chu",
	"last_head": "tong_chu",
}
static var _record_mutex: Mutex = Mutex.new()
static var _record_cache: Dictionary = {}
const _MAX_RECORD_CACHE: int = 64


## Returns the parsed `crafting_diagrams.json` configuration dictionary.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


## Rule 7: the effective level, min(L, min(max_level, skill + 1) + 2 with the keystone Formation Within a Formation),
## never above the diagram's own [param own_max] (rule 1, user 2026-11-24).
static func level_eff(gd: GameData, level: int, skill: int, keystone: bool = false, own_max: int = 99) -> int:
	var cap: int = mini(int(cfg(gd).strength.max_level), skill + 1) + (2 if keystone else 0)
	return maxi(1, mini(mini(level, cap), own_max))


## Returns the parsed `sects_teaching.json` configuration dictionary.
static func teaching(gd: GameData) -> Dictionary:
	return gd.file(TEACH_FILE)


## The formations the fixed sect [param sect_key] teaches: [{id, rank}] ([] for a generated sect or none).
static func taught_at(gd: GameData, sect_key: String) -> Array:
	return Array(teaching(gd).get("sects", {}).get(sect_key, []))


## The contribution it costs to be taught a formation of [param grade].
static func learn_cost(gd: GameData, grade: int) -> int:
	var c: Array = teaching(gd).get("cost_contribution", [60, 200, 600, 1500, 4000])
	return int(c[clampi(grade, 0, c.size() - 1)])


## Whether rank [param have] reaches rank [param need] (the sect ladder's order).
static func rank_reaches(have: String, need: String) -> bool:
	return RANKS.find(str(_RANK_ALIASES.get(have, have))) >= RANKS.find(str(_RANK_ALIASES.get(need, need)))


## A formation manual's formation for a finder of [param realm] ("" for none): any catalogue formation
## whose realm_min is at most realm + realm_ahead, weighted by grade (sects_teaching.json manual).
## Special diagrams require the finder to have reached realm_min (never ahead) and roll at special_weight_mult.
static func manual_pick(gd: GameData, rng: RandomNumberGenerator, realm: int) -> String:
	var t: Dictionary = teaching(gd)
	var m: Dictionary = t.get("manual", {})
	var special: Array = t.get("special", [])
	var w: Array = m.get("grade_weight", [1.0])
	var special_mult: float = float(m.get("special_weight_mult", 0.35))
	var starter: String = str(cfg(gd).get("starter", ""))
	var max_r: int = realm + int(m.get("realm_ahead", 1))
	var ids: Array = []
	var weights: Array = []
	for d in Array(cfg(gd).get("diagrams", [])):
		var did: String = str(d.id)
		var r_min: int = int(d.get("realm_min", 0))
		var is_spec: bool = special.has(did)
		if did == starter or r_min > max_r:
			continue
		if is_spec and (special_mult <= 0.0 or realm < r_min):
			continue
		var base_w: float = 1.0 if w.is_empty() else float(w[clampi(int(d.get("grade", 0)), 0, w.size() - 1)])
		ids.append(did)
		weights.append(base_w * special_mult if is_spec else base_w)
	var idx: int = RngUtils.weighted_index(rng, weights)
	return "" if idx < 0 else str(ids[idx])


static func _gd_entry(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var c_dict: Dictionary = cfg(gd)
	var raw_diags_v: Variant = c_dict.get("diagrams", null)
	var diag_count: int = (raw_diags_v as Array).size() if raw_diags_v is Array else 0
	var gid: int = gd.get_instance_id()
	_record_mutex.lock()
	var entry: Variant = _record_cache.get(gid, null)
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if (
			is_instance_id_valid(gid)
			and is_same(instance_from_id(gid), gd)
			and is_same(ed.get("cfg", null), c_dict)
			and int(ed.get("diag_count", -1)) == diag_count
		):
			_record_mutex.unlock()
			return ed
	_record_mutex.unlock()
	var by_id: Dictionary = {}
	if raw_diags_v is Array:
		for raw_d in raw_diags_v as Array:
			if raw_d is Dictionary:
				var did: String = str((raw_d as Dictionary).get("id", ""))
				if did != "" and not by_id.has(did):
					by_id[did] = raw_d
	var new_entry := {"cfg": c_dict, "diag_count": diag_count, "by_id": by_id, "plans": {}}
	_record_mutex.lock()
	if _record_cache.size() >= _MAX_RECORD_CACHE:
		var dead: Array = []
		for cid in _record_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_record_cache.erase(cid)
		if _record_cache.size() >= _MAX_RECORD_CACHE:
			_record_cache.clear()
	_record_cache[gid] = new_entry
	_record_mutex.unlock()
	return new_entry


static func _record_index(gd: GameData) -> Dictionary:
	var ed: Dictionary = _gd_entry(gd)
	return ed["by_id"] as Dictionary if ed.has("by_id") else {}


## The catalogue record of [param id] in O(1) ({} when unknown; the default line has no record).
static func record_of(gd: GameData, id: String) -> Dictionary:
	if gd == null or id == "":
		return {}
	var hit: Variant = _record_index(gd).get(id, null)
	return hit as Dictionary if hit is Dictionary else {}


## Rule 7 (amended 2026-11-24): whether a node or link [param entry] is open at [param level] (its unlock, 1 default).
static func is_open(entry: Dictionary, level: int) -> bool:
	return int(entry.get("unlock", 1)) <= level


## The number of nodes of [param diagram] open at [param level] (rule 3's N).
static func open_count(diagram: Dictionary, level: int) -> int:
	var nodes_v: Variant = diagram.get("nodes", null)
	if not (nodes_v is Array):
		return 0
	var cnt: int = 0
	for n in nodes_v as Array:
		if int((n as Dictionary).get("unlock", 1)) <= level:
			cnt += 1
	return cnt


## F1: diagram strength S = clamp(grade_mult[g] × level_growth^(L−1) × (1 + formation_power_pct / 100), S_min, S_max).
static func strength(gd: GameData, grade: int, level: int, power_pct: float) -> float:
	var st: Dictionary = cfg(gd).strength
	var g: Array = st.grade_mult
	return clamp_s(
		gd,
		float(g[clampi(grade, 0, g.size() - 1)]) * pow(float(st.level_growth), level - 1) * (1.0 + power_pct / 100.0)
	)


## F1's clamp to [S_min, S_max].
static func clamp_s(gd: GameData, v: float) -> float:
	var st: Dictionary = cfg(gd).strength
	return clampf(v, float(st.s_min), float(st.s_max))


## F1: an authored number on a node of [param polarity] at strength [param s] and share [param share]. A negative-
## polarity node (a drawback) is scaled by the share only; positive and conditioned nodes by S and the share.
static func scaled(v: float, polarity: String, s: float, share: float) -> float:
	return v * share if polarity == "-" else v * s * share


## Rule 9 and Combat rule 12: the share by situation (FightRequest.Situation), whether the diagram is laid,
## and whether the holder has diagram_always (a-formation-that-walks: full laid share in ambush or blind fights).
static func share_of(gd: GameData, situation: int, laid: bool, diagram_always: bool = false) -> float:
	var sh: Dictionary = cfg(gd).share
	if laid and (situation == FightRequest.Situation.FORESEEN or diagram_always):
		return float(sh.laid)
	return float(sh.blind) if situation == FightRequest.Situation.BLIND else float(sh.carried)


## F2: linh thạch to lay a diagram of [param n] nodes, grade [param grade], effective level [param level], for an
## owner of realm [param realm]: ceil(N × fuel_frac[g] × fuel_growth^(L−1) × linh_thach_max[realm] − 1e-6).
static func fuel(gd: GameData, n: int, grade: int, level: int, realm: int) -> int:
	var fu: Dictionary = cfg(gd).fuel
	var ff: Array = fu.fuel_frac
	var budget: float = float(
		gd.file("events_budgets").per_realm[str(gd.realm(clampi(realm, 0, gd.realms().size() - 1)).id)].linh_thach_max
	)
	return int(
		ceil(
			(
				float(n) * float(ff[clampi(grade, 0, ff.size() - 1)]) * pow(float(fu.fuel_growth), level - 1) * budget
				- 1e-6
			)
		)
	)


## F3: linh thạch to raise a diagram of [param grade] to level [param level], cost_lt[g] × cost_growth^max(0, L−2).
static func raise_cost(gd: GameData, grade: int, level: int) -> int:
	var c: Dictionary = cfg(gd)
	var exp_pow: int = maxi(0, level - 2)
	return int(round(float(c.cost_lt[clampi(grade, 0, c.cost_lt.size() - 1)]) * pow(float(c.cost_growth), exp_pow)))


## F6: the share of maximum linh lực the diagram holds, reserve_share × (1 − min(efficiency, 50) / 100); never scaled.
static func reserved(diagram: Dictionary, efficiency_pct: float) -> float:
	return float(diagram.get("reserve_share", 0.0)) * (1.0 - minf(efficiency_pct, 50.0) / 100.0)


## Counts unique regular arts placed in open nodes of [param diagram] at [param level].
## When [param profile] is provided, excludes free-slot arts, the profile's Phù Bảo id, and zero-stock talismans
## (mirroring [method apply]).
static func placed_count(
	diagram: Dictionary, placement: Array, level: int = 99, profile: FighterProfile = null
) -> int:
	var nodes_v: Variant = diagram.get("nodes", null)
	if not (nodes_v is Array):
		return 0
	var nodes: Array = nodes_v as Array
	var by_id := {}
	var pb_id: String = ""
	if profile != null:
		for a in profile.arts:
			if a != null:
				by_id[str(a.id)] = a
		if not profile.phu_bao.is_empty():
			pb_id = str(profile.phu_bao.get("id", ""))
	var seen := {}
	var cnt: int = 0
	for ni in mini(nodes.size(), placement.size()):
		if not is_open(nodes[ni] as Dictionary, level):
			continue
		var raw_aid: Variant = placement[ni]
		if raw_aid == null:
			continue
		var aid: String = str(raw_aid)
		if aid == "" or aid == "phu_bao" or (pb_id != "" and aid == pb_id) or seen.has(aid):
			continue
		if profile != null:
			if not by_id.has(aid):
				continue
			var cand: ArtDef = by_id[aid] as ArtDef
			if (
				cand == null
				or cand.talisman_free_slot
				or cand.free_slot_kind != ""
				or (cand.is_talisman and cand.talisman_stock == 0)
			):
				continue
		seen[aid] = true
		cnt += 1
	return cnt


## Rules 3 and 9a (partial-fill occupancy): whether [param diagram] can be set with [param slot_count] art slots
## and [param placed_arts_count] placed arts (or [method open_count] when omitted / negative), beside
## [param other_reserved] (wards' effective reservations) under reserve_cap. Empty open nodes stay inert so
## upgrading a diagram past slot_count never self-bricks. {ok, reason}.
static func can_set(
	diagram: Dictionary,
	slot_count: int,
	other_reserved: float,
	efficiency_pct: float,
	reserve_cap: float,
	level: int = 99,
	placed_arts_count: int = -1
) -> Dictionary:
	var occ: int = open_count(diagram, level) if placed_arts_count < 0 else placed_arts_count
	if occ > slot_count:
		var lbl: String = "open nodes" if placed_arts_count < 0 else "placed arts"
		return {
			"ok": false,
			"reason": "%d %s exceed %d art slots: it cannot be set" % [occ, lbl, slot_count]
		}
	if other_reserved + reserved(diagram, efficiency_pct) > reserve_cap + 1e-9:
		return {
			"ok": false, "reason": "its reservation would pass the cap of %.0f %%: drop a ward" % (reserve_cap * 100.0)
		}
	return {"ok": true, "reason": ""}


# --- F4: NPC fit and placement ----------------------------------------------------------------------------------


static func _matches(node: Dictionary, tags: Array) -> bool:
	for t in node.get("rule", {}).get("scope", []):
		if not tags.has(str(t)):
			return false
	return true


static func _build_plan(diagram: Dictionary, level: int) -> Dictionary:
	var nodes_v: Variant = diagram.get("nodes", null)
	var nodes: Array = nodes_v as Array if nodes_v is Array else []
	var n_nodes: int = nodes.size()
	var open_cnt: int = 0
	var pos_indices := PackedInt32Array()
	var pos_scores := PackedFloat64Array()
	var pos_scopes: Array = []
	var max_fit: float = 0.0
	for i in n_nodes:
		var nd: Dictionary = nodes[i] as Dictionary
		if int(nd.get("unlock", 1)) > level:
			continue
		open_cnt += 1
		var sc: float = float(nd.get("node_score", 0.0))
		if sc <= 0.0:
			continue
		max_fit += sc
		var rule_v: Variant = nd.get("rule", null)
		var scope_packed := PackedStringArray()
		if rule_v is Dictionary:
			var sc_v: Variant = (rule_v as Dictionary).get("scope", null)
			if sc_v is Array and not (sc_v as Array).is_empty():
				var sc_arr: Array = sc_v as Array
				scope_packed.resize(sc_arr.size())
				for si in sc_arr.size():
					scope_packed[si] = str(sc_arr[si])
			elif sc_v is PackedStringArray:
				scope_packed = sc_v as PackedStringArray
		var ins: int = pos_indices.size()
		pos_indices.append(i)
		pos_scores.append(sc)
		pos_scopes.append(scope_packed)
		while ins > 0 and sc > pos_scores[ins - 1]:
			pos_indices[ins] = pos_indices[ins - 1]
			pos_scores[ins] = pos_scores[ins - 1]
			pos_scopes[ins] = pos_scopes[ins - 1]
			ins -= 1
		pos_indices[ins] = i
		pos_scores[ins] = sc
		pos_scopes[ins] = scope_packed
	return {
		"rec": diagram,
		"id": str(diagram.get("id", "")),
		"node_count": n_nodes,
		"open_count": open_cnt,
		"pos_indices": pos_indices,
		"pos_scores": pos_scores,
		"pos_scopes": pos_scopes,
		"max_fit": max_fit
	}


static func _plans_for_level(gd: GameData, level: int) -> Dictionary:
	var ed: Dictionary = _gd_entry(gd)
	if ed.is_empty():
		return {}
	var plans_by_lv: Dictionary = ed["plans"] as Dictionary
	_record_mutex.lock()
	var lv_v: Variant = plans_by_lv.get(level, null)
	if lv_v is Dictionary:
		_record_mutex.unlock()
		return lv_v as Dictionary
	_record_mutex.unlock()
	var built: Dictionary = {}
	var by_id: Dictionary = ed["by_id"] as Dictionary
	for did in by_id:
		built[did] = _build_plan(by_id[did] as Dictionary, level)
	_record_mutex.lock()
	if not plans_by_lv.has(level):
		plans_by_lv[level] = built
	else:
		built = plans_by_lv[level] as Dictionary
	_record_mutex.unlock()
	return built


## Returns the cached static node plan for [param diagram] at [param level] under [param gd] (or builds one on the fly
## when [param diagram] is not the exact catalogue record instance).
static func plan_for(gd: GameData, diagram: Dictionary, level: int) -> Dictionary:
	if gd != null:
		var did: String = str(diagram.get("id", ""))
		if did != "":
			var hit_v: Variant = _plans_for_level(gd, level).get(did, null)
			if hit_v is Dictionary and is_same((hit_v as Dictionary)["rec"], diagram):
				return hit_v as Dictionary
	return _build_plan(diagram, level)


static func _build_tag_masks(arts: Array) -> Dictionary:
	var tag_mask: Dictionary = {}
	for ai in arts.size():
		var tags_v: Variant = (arts[ai] as Dictionary).get("tags", null)
		if tags_v == null:
			continue
		var bit: int = 1 << ai
		if tags_v is Array:
			for t in tags_v as Array:
				var ts: String = t if t is String else str(t)
				tag_mask[ts] = int(tag_mask.get(ts, 0)) | bit
		elif tags_v is PackedStringArray:
			for t in tags_v as PackedStringArray:
				tag_mask[t] = int(tag_mask.get(t, 0)) | bit
	return tag_mask


static func _scope_cand(avail: int, scope: PackedStringArray, tag_mask: Dictionary) -> int:
	var sn: int = scope.size()
	if sn == 0:
		return avail
	if sn == 1:
		return avail & int(tag_mask.get(scope[0], 0))
	var cand: int = avail
	for si in sn:
		cand &= int(tag_mask.get(scope[si], 0))
		if cand == 0:
			break
	return cand


static func _eval_fit_bitmask(plan: Dictionary, all_mask: int, tag_mask: Dictionary) -> float:
	if all_mask == 0:
		return 0.0
	var pos_scores: PackedFloat64Array = plan["pos_scores"] as PackedFloat64Array
	var pos_scopes: Array = plan["pos_scopes"] as Array
	var avail: int = all_mask
	var fit: float = 0.0
	for k in pos_scores.size():
		if avail == 0:
			break
		var cand: int = _scope_cand(avail, pos_scopes[k] as PackedStringArray, tag_mask)
		if cand != 0:
			avail &= ~(cand & -cand)
			fit += pos_scores[k]
	return fit


static func _place_bitmask(plan: Dictionary, arts: Array, all_mask: int, tag_mask: Dictionary) -> Dictionary:
	var placement: Array = []
	placement.resize(int(plan["node_count"]))
	placement.fill("")
	if all_mask == 0:
		return {"fit": 0.0, "placement": placement}
	var pos_indices: PackedInt32Array = plan["pos_indices"] as PackedInt32Array
	var pos_scores: PackedFloat64Array = plan["pos_scores"] as PackedFloat64Array
	var pos_scopes: Array = plan["pos_scopes"] as Array
	var avail: int = all_mask
	var fit: float = 0.0
	for k in pos_scores.size():
		if avail == 0:
			break
		var cand: int = _scope_cand(avail, pos_scopes[k] as PackedStringArray, tag_mask)
		if cand != 0:
			var low_bit: int = cand & -cand
			avail &= ~low_bit
			var ai: int = 0
			var m: int = low_bit
			while (m & 1) == 0:
				m >>= 1
				ai += 1
			placement[pos_indices[k]] = str((arts[ai] as Dictionary).id)
			fit += pos_scores[k]
	return {"fit": fit, "placement": placement}


static func _place_general(plan: Dictionary, arts: Array) -> Dictionary:
	var placement: Array = []
	placement.resize(int(plan["node_count"]))
	placement.fill("")
	var n_arts: int = arts.size()
	if n_arts == 0:
		return {"fit": 0.0, "placement": placement}
	var pos_indices: PackedInt32Array = plan["pos_indices"] as PackedInt32Array
	var pos_scores: PackedFloat64Array = plan["pos_scores"] as PackedFloat64Array
	var pos_scopes: Array = plan["pos_scopes"] as Array
	var art_tags: Array = []
	art_tags.resize(n_arts)
	for ai in n_arts:
		var tv: Variant = (arts[ai] as Dictionary).get("tags", null)
		art_tags[ai] = tv as Array if tv is Array else (Array(tv) if tv != null else [])
	var used := PackedByteArray()
	used.resize(n_arts)
	used.fill(0)
	var fit: float = 0.0
	for k in pos_scores.size():
		var scope: PackedStringArray = pos_scopes[k] as PackedStringArray
		var sn: int = scope.size()
		for ai in n_arts:
			if used[ai] != 0:
				continue
			var ok: bool = true
			if sn > 0:
				var t_arr: Array = art_tags[ai] as Array
				for si in sn:
					if not t_arr.has(scope[si]):
						ok = false
						break
			if ok:
				used[ai] = 1
				placement[pos_indices[k]] = str((arts[ai] as Dictionary).id)
				fit += pos_scores[k]
				break
	return {"fit": fit, "placement": placement}


static func _place_with_plan(plan: Dictionary, arts: Array) -> Dictionary:
	var n_arts: int = arts.size()
	if n_arts <= 62:
		return _place_bitmask(
			plan, arts, (1 << n_arts) - 1 if n_arts > 0 else 0, _build_tag_masks(arts) if n_arts > 0 else {}
		)
	return _place_general(plan, arts)


## F4: places arts [param arts] ([{id, tags}], pool order) in [param diagram]'s nodes greedily (nodes by descending
## |node_score|, ties by index; each takes the unplaced art with the highest node_score × m, ties by pool order).
## Returns {fit, placement: [art id or "" per node]}.
static func place(diagram: Dictionary, arts: Array, level: int = 99) -> Dictionary:
	return _place_with_plan(_build_plan(diagram, level), arts)


## [method place] using [param gd]'s cached static node plan for catalogue diagrams (100% bit-identical to [method place]).
static func place_for(gd: GameData, diagram: Dictionary, arts: Array, level: int = 99) -> Dictionary:
	return _place_with_plan(plan_for(gd, diagram, level), arts)


## Rule 12 and F4: the diagram an NPC takes from [param allowed] for its arts: the highest fit, ties to fewer nodes
## then the lower id; none (the default line) when the best fit is at or below fit_min. {diagram, placement, fit}.
static func choose(gd: GameData, allowed: Array, arts: Array) -> Dictionary:
	if allowed.is_empty():
		return {"diagram": {}, "placement": [], "fit": 0.0}
	var lv1_plans: Dictionary = _plans_for_level(gd, 1) if gd != null else {}
	var n_arts: int = arts.size()
	var use_mask: bool = n_arts <= 62
	var all_mask: int = (1 << n_arts) - 1 if (use_mask and n_arts > 0) else 0
	var tag_mask: Dictionary = _build_tag_masks(arts) if (use_mask and n_arts > 0) else {}
	var has_best: bool = false
	var best_d: Dictionary = {}
	var best_plan: Dictionary = {}
	var best_placement: Array = []
	var best_fit: float = -INF
	var best_nd: int = 0
	var best_id: String = ""
	for raw_d in allowed:
		var d: Dictionary = raw_d as Dictionary
		var did: String = str(d.get("id", ""))
		var hit_v: Variant = lv1_plans.get(did, null)
		var plan: Dictionary = (
			hit_v as Dictionary
			if (hit_v is Dictionary and is_same((hit_v as Dictionary)["rec"], d))
			else _build_plan(d, 1)
		)
		if has_best and float(plan["max_fit"]) < best_fit - 1e-6:
			continue
		var fit: float
		var pl_opt: Array = []
		if use_mask:
			fit = _eval_fit_bitmask(plan, all_mask, tag_mask)
		else:
			var r: Dictionary = _place_general(plan, arts)
			fit = float(r.fit)
			pl_opt = r.placement as Array
		var nd: int = int(plan["node_count"])
		var better: bool = (
			not has_best
			or fit > best_fit + 1e-9
			or (absf(fit - best_fit) <= 1e-9 and (nd < best_nd or (nd == best_nd and did < best_id)))
		)
		if better:
			has_best = true
			best_d = d
			best_plan = plan
			best_fit = fit
			best_nd = nd
			best_id = did
			if not use_mask:
				best_placement = pl_opt
	if not has_best or best_fit <= float(cfg(gd).fit_min):
		return {"diagram": {}, "placement": [], "fit": 0.0}
	if use_mask:
		best_placement = _place_bitmask(best_plan, arts, all_mask, tag_mask)["placement"] as Array
	return {"diagram": best_d, "placement": best_placement, "fit": best_fit}


# --- Compiling into the loadout (Combat owns the fight; Formations owns the record) ------------------------------


## Compiles [param diagram] into [param p] (a compiled FighterProfile): the arts named in [param placement] go to the
## diagram's nodes in node order, the rest follow as plain slots in their order (rules 3-4); each node's rule is set
## on a copy of its art (Modifier nodes as per-art numbers, gate nodes as guards), scaled by F1 ([param s], [param
## share]); feeds become the profile's feed list; the reservation is added (rule 9a). Empty nodes are inert. Returns
## the Breakdown lines (rule 11).
static func apply(
	gd: GameData,
	p: FighterProfile,
	diagram: Dictionary,
	placement: Array,
	s: float,
	share: float,
	efficiency_pct: float = 0.0,
	level: int = 99
) -> Array:
	var lines: Array = []
	if diagram.is_empty():
		return lines
	var nodes: Array = diagram.get("nodes", [])
	var by_id := {}
	for a in p.arts:
		by_id[str(a.id)] = a
	var node_art: Array = []
	var placed := {}
	var pb_id: String = str(p.phu_bao.get("id", "")) if not p.phu_bao.is_empty() else ""
	var pb_armed: bool = bool(p.phu_bao.get("armed", false)) if not p.phu_bao.is_empty() else false
	var pb_node: int = -1
	for ni in nodes.size():
		var raw_aid: Variant = placement[ni] if ni < placement.size() else null
		var aid: String = (str(raw_aid) if raw_aid != null else "") if is_open(nodes[ni], level) else ""
		if aid != "" and pb_id != "" and (aid == pb_id or aid == "phu_bao"):
			if pb_armed and int(p.phu_bao.get("uses_per_fight", 1)) > 0:
				pb_node = ni
				p.phu_bao["in_formation"] = true
			node_art.append(null)
			continue
		if aid != "" and by_id.has(aid) and not placed.has(aid):
			var cand: ArtDef = by_id[aid]
			if cand.talisman_free_slot or cand.free_slot_kind != "" or (cand.is_talisman and cand.talisman_stock == 0):
				node_art.append(null)
				continue
			placed[aid] = true
			node_art.append(_copy(cand))
		else:
			node_art.append(null)
	var tags_of := func(i: int) -> Array:
		return (
			Array(p.phu_bao.get("tags", []))
			if i == pb_node
			else ([] if node_art[i] == null else Array(node_art[i].tags_s))
		)
	var adj := {}
	for l in diagram.get("links", []):
		if str(l.kind) == "adj" and is_open(l, level):
			for pair in [[int(l.a) - 1, int(l.b) - 1], [int(l.b) - 1, int(l.a) - 1]]:
				if not adj.has(pair[0]):
					adj[pair[0]] = []
				adj[pair[0]].append(pair[1])
	var cost_min: float = float(cfg(gd).node_cost_min_pct)
	for ni in nodes.size():
		var is_pb: bool = ni == pb_node
		var art: ArtDef = null if is_pb else node_art[ni]
		if not is_pb and art == null:
			continue
		var node: Dictionary = nodes[ni]
		var rule: Dictionary = node.get("rule", {})
		var pol: String = str(node.get("polarity", "+"))
		match str(rule.get("type", "")):
			"mod":
				var ntags: Array = Array(p.phu_bao.get("tags", [])) if is_pb else Array(art.tags_s)
				if _matches(node, ntags):
					var v: float = scaled(float(rule.value), pol, s, share)
					if is_pb:
						_set_phu_bao_mod(p.phu_bao, str(rule.key), v)
						lines.append(
							"node %d (%s %s): phu_bao %s %+.1f%%" % [ni + 1, pol, str(rule.key), str(rule.key), v]
						)
					else:
						_set_mod(art, str(rule.key), v, cost_min)
						lines.append(
							"node %d (%s %s): %s %+.1f%% on %s" % [ni + 1, pol, str(rule.key), str(rule.key), v, art.id]
						)
			"adj_mod":
				var hit: bool = false
				for o in adj.get(ni, []):
					if Array(tags_of.call(o)).has(str(rule.tag)):
						hit = true
				if hit:
					var v2: float = scaled(float(rule.value), pol, s, share)
					if is_pb:
						_set_phu_bao_mod(p.phu_bao, str(rule.key), v2)
						lines.append(
							(
								"node %d (%s, beside %s): phu_bao %s %+.1f%%"
								% [ni + 1, pol, str(rule.tag), str(rule.key), v2]
							)
						)
					else:
						_set_mod(art, str(rule.key), v2, cost_min)
						lines.append(
							(
								"node %d (%s, beside %s): %s %+.1f%% on %s"
								% [ni + 1, pol, str(rule.tag), str(rule.key), v2, art.id]
							)
						)
			"gate":
				var g: Array[EffectDef.CondDef] = EffectCompiler.new(CombatConstants.from_game_data(gd)).compile_conds(
					[rule.cond], "diagram %s node %d" % [diagram.get("id", ""), ni + 1], {}
				)
				if is_pb:
					var cur_g: Array[EffectDef.CondDef] = p.phu_bao_gate_conds.duplicate()
					cur_g.append_array(g)
					p.phu_bao_gate_conds = cur_g
					var raw_gc: Array = Array(p.phu_bao.get("gate_conds", [])).duplicate(true)
					raw_gc.append((rule.cond as Dictionary).duplicate(true))
					p.phu_bao["gate_conds"] = raw_gc
					lines.append(
						(
							"node %d (gate): phu_bao fires only while %s %s %s"
							% [ni + 1, rule.cond.read, rule.cond.op, str(rule.cond.value)]
						)
					)
				else:
					var guards: Array[EffectDef.CondDef] = art.guards.duplicate()
					guards.append_array(g)
					art.guards = guards
					lines.append(
						(
							"node %d (gate): %s fires only while %s %s %s"
							% [ni + 1, art.id, rule.cond.read, rule.cond.op, str(rule.cond.value)]
						)
					)
	var arts: Array[ArtDef] = []
	var node_slot := {}
	for ni in nodes.size():
		if node_art[ni] != null:
			node_slot[ni] = arts.size()
			arts.append(node_art[ni])
	for a in p.arts:
		if not placed.has(str(a.id)):
			arts.append(a)
	p.arts = arts
	var feeds: Array = []
	for l in diagram.get("links", []):
		if str(l.kind) != "feed" or not is_open(l, level):
			continue
		var fi: int = int(l.from) - 1
		var ti: int = int(l.to) - 1
		if not node_slot.has(fi) or not node_slot.has(ti):
			continue
		var secs: float = scaled(float(l.seconds), "+", s, share)
		feeds.append([int(node_slot[fi]), int(node_slot[ti]), CombatConstants.ms(secs)])
		lines.append("feed %d -> %d: %.2f s" % [fi + 1, ti + 1, secs])
	p.feeds = feeds
	var res: float = reserved(diagram, efficiency_pct)
	if res > 0.0:
		p.reserved += res
		lines.append("reserved %.1f%% of linh lực" % (res * 100.0))
	lines.append("diagram %s: S %.2f, share %.0f%%" % [diagram.get("id", ""), s, share * 100.0])
	return lines


static func _set_mod(art: ArtDef, key: String, v: float, cost_min_pct: float = -50.0) -> void:
	match key:
		"art_speed_pct":
			art.node_speed_pct += v
		"art_cost_pct":
			if art.is_talisman:
				if v > 0.0:
					art.talisman_cost_cd_mult *= 1.0 + v / 100.0
			else:
				art.node_cost_pct = maxf(cost_min_pct, art.node_cost_pct + v)
		"damage_pct":
			art.m_mult *= 1.0 + v / 100.0


static func _set_phu_bao_mod(pb: Dictionary, key: String, v: float) -> void:
	match key:
		"art_cost_pct":
			if v > 0.0:
				var new_cd: float = float(pb.get("ready_cd", 2.5)) * (1.0 + v / 100.0)
				pb["ready_cd"] = new_cd
				pb["ready_cd_ms"] = CombatConstants.ms(new_cd)
		"damage_pct":
			if v < 0.0:
				pb["neg_dmg_mult"] = maxf(0.50, float(pb.get("neg_dmg_mult", 1.0)) * (1.0 + v / 100.0))


static func _copy(a: ArtDef) -> ArtDef:
	var b := ArtDef.new()
	for prop in a.get_property_list():
		if (int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			var nm: String = str(prop.name)
			b.set(nm, a.get(nm))
	if a.has_meta(&"has_user_guard"):
		b.set_meta(&"has_user_guard", a.get_meta(&"has_user_guard"))
	return b


## True when [param c] is the player character (either on [member Character.is_player] or in [param db]).
static func is_player_character(db: WorldDB, c: Character) -> bool:
	return (
		c != null
		and (
			c.is_player or (db != null and c.id != "" and bool(db.peek_record("people", c.id).get("is_player", false)))
		)
	)


## True when [param preset] is still legally owned/known by [param c] (handles inline test `record` fixtures,
## crafted `item_id` ownership in [param db], and taught `id` membership in [member Character.known_diagrams]).
static func is_preset_owned(db: WorldDB, c: Character, preset: Dictionary) -> bool:
	if c == null or preset.is_empty():
		return false
	var inline_rec: Variant = preset.get("record", null)
	if inline_rec is Dictionary and not (inline_rec as Dictionary).is_empty():
		return true
	var item_id: String = str(preset.get("item_id", ""))
	if item_id != "":
		var it: Dictionary = db.get_record("items", item_id) if db != null else {}
		return not it.is_empty() and str(it.get("owner_id", "")) == c.id and it.get("destroyed_year", null) == null
	var did: String = str(preset.get("id", ""))
	if did == "":
		return false
	return (
		c.known_diagrams.any(func(k): return k is Dictionary and str((k as Dictionary).get("id", "")) == did)
		if is_player_character(db, c)
		else true
	)


## Returns the player's active Foreseen preset (with legacy fallback to [member Character.diagram] when both dual
## presets are empty on synthetic fixtures).
static func player_foreseen_preset(c: Character) -> Dictionary:
	if c == null:
		return {}
	if not c.diagram_preset_foreseen.is_empty():
		return c.diagram_preset_foreseen
	return c.diagram if (c.diagram_preset_ambush.is_empty() and not c.diagram.is_empty()) else {}


## Returns the player's active Ambush/Blind preset (with legacy fallback to [member Character.diagram] when both dual
## presets are empty on synthetic fixtures).
static func player_ambush_preset(c: Character) -> Dictionary:
	if c == null:
		return {}
	if not c.diagram_preset_ambush.is_empty():
		return c.diagram_preset_ambush
	return c.diagram if (c.diagram_preset_foreseen.is_empty() and not c.diagram.is_empty()) else {}


## Resolves ordered `[preset_dict, allow_lay_bool]` candidates for [param c] in [param situation]
## (guidance-layer.md Rule 6, formations.md Rule 9 `diagram_always`, AC-GL-16).
static func resolve_preset_candidates(
	c: Character, db: WorldDB, situation: int, diagram_always: bool = false, preset_override: Dictionary = {}
) -> Array:
	if c == null:
		return []
	if not preset_override.is_empty():
		var has_rec: bool = (
			preset_override.has("record")
			and preset_override.record is Dictionary
			and not (preset_override.record as Dictionary).is_empty()
		)
		if (
			bool(preset_override.get("clear", false))
			or (preset_override.has("id") and str(preset_override.get("id", "")) == "" and not has_rec)
		):
			return []
		return [
			[
				preset_override,
				(
					bool(preset_override.get("lay", true))
					if (situation == FightRequest.Situation.FORESEEN or diagram_always)
					else false
				)
			]
		]
	if not is_player_character(db, c):
		return [] if c.diagram.is_empty() else [[c.diagram, bool(c.diagram.get("lay", true))]]
	var pf: Dictionary = player_foreseen_preset(c)
	var pa: Dictionary = player_ambush_preset(c)
	if situation == FightRequest.Situation.FORESEEN:
		return [] if pf.is_empty() else [[pf, bool(pf.get("lay", true))]]
	if diagram_always:
		var out: Array = []
		if not pf.is_empty():
			out.append([pf, bool(pf.get("lay", true))])
		if not pa.is_empty():
			out.append([pa, false])
		return out
	return [] if pa.is_empty() else [[pa, false]]


## Rules 3, 7-12: compiles [param c]'s diagram into fighter [param p] for a fight in [param situation]: for the player
## selects `diagram_preset_foreseen` in `FORESEEN` (or in `AMBUSH`/`BLIND` when `p.diagram_always` holds per Rule 9) and
## `diagram_preset_ambush` (`lay: false`) in `AMBUSH`/`BLIND` (or [param preset_override] when provided), falling back
## safely to the default line on empty, unowned/sold, over-slot, or over-`reserve_cap` presets; NPCs keep `c.diagram`
## (or F4 best fit when `npc_use` is enabled). With [param pending] (an Array) fuel is deferred for [method pay_fuel].
static func compile_for(
	gd: GameData,
	db: WorldDB,
	c: Character,
	p: FighterProfile,
	sheet: StatSheet,
	situation: int,
	slot_count: int,
	pending: Variant = null,
	preset_override: Dictionary = {}
) -> Array:
	return Array(compile_for_info(gd, db, c, p, sheet, situation, slot_count, pending, preset_override).lines)


## [method compile_for], telling what it did: {lines, applied (the diagram is in the loadout), laid, share, fuel, id}, so
## a screen shows the formation the fight really used (carried when the fuel was short, the default line when it
## could not be set).
static func compile_for_info(
	gd: GameData,
	db: WorldDB,
	c: Character,
	p: FighterProfile,
	sheet: StatSheet,
	situation: int,
	slot_count: int,
	pending: Variant = null,
	preset_override: Dictionary = {}
) -> Dictionary:
	var info := {"lines": [], "applied": false, "laid": false, "share": 1.0, "fuel": 0, "id": ""}
	if p == null or c == null:
		return info
	var skill: int = c.skill_level("tran_phap")
	if slot_count < 0:
		var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
		slot_count = (
			int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) + (int(sheet.total("bonus_slots")) if sheet != null else 0)
		)
	var eff: float = sheet.total("reserve_eff_pct") if sheet != null else 0.0
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var fail_lines: Array = []
	var chosen_record: Dictionary = {}
	var chosen_placement: Array = []
	var chosen_level: int = 1
	var chosen_lay: bool = true
	for cand in resolve_preset_candidates(c, db, situation, p.diagram_always, preset_override):
		var cand_set: Dictionary = cand[0]
		if not is_preset_owned(db, c, cand_set):
			fail_lines.append("diagram %s not owned: the default line" % str(cand_set.get("id", "")))
			continue
		var rec_c: Dictionary = Dictionary(cand_set.get("record", {}))
		if rec_c.is_empty() and str(cand_set.get("id", "")) != "":
			rec_c = record_of(gd, str(cand_set.id))
		if rec_c.is_empty():
			fail_lines.append("diagram %s unknown: the default line" % str(cand_set.get("id", "")))
			continue
		var lv_c: int = maxi(1, int(cand_set.get("level", 1)))
		var l_eff_c: int = level_eff(gd, lv_c, skill, c.has_capability(15), int(rec_c.get("max_level", 99)))
		var cand_pl: Array = Array(cand_set.get("placement", []))
		var occ_c: int = -1 if cand_pl.is_empty() else placed_count(rec_c, cand_pl, l_eff_c, p)
		var ok_c: Dictionary = can_set(
			rec_c,
			slot_count,
			p.reserved,
			eff,
			k.reserve_cap,
			l_eff_c,
			occ_c
		)
		if not bool(ok_c.ok):
			fail_lines.append("diagram %s not set (%s): the default line" % [rec_c.get("id", ""), ok_c.reason])
			continue
		chosen_record = rec_c
		chosen_placement = Array(cand_set.get("placement", []))
		chosen_level = lv_c
		chosen_lay = bool(cand[1])
		break
	if chosen_record.is_empty():
		info.lines = fail_lines
		return info
	var l_eff: int = level_eff(gd, chosen_level, skill, c.has_capability(15), int(chosen_record.get("max_level", 99)))
	var prep: Dictionary = prepare(
		gd, db, c, chosen_record, l_eff, situation, chosen_lay, pending == null, p.diagram_always
	)
	if bool(prep.laid) and pending is Array:
		pending.append([c, int(prep.fuel)])
	var s: float = strength(
		gd, int(chosen_record.get("grade", 0)), l_eff, sheet.total("formation_power_pct") if sheet != null else 0.0
	)
	var lines: Array = apply(gd, p, chosen_record, chosen_placement, s, float(prep.share), eff, l_eff)
	p.formation_standing = bool(prep.laid)
	if bool(prep.laid):
		lines.append("laid: %d linh thạch burnt" % int(prep.fuel))
	return {
		"lines": lines,
		"applied": true,
		"laid": bool(prep.laid),
		"share": float(prep.share),
		"fuel": int(prep.fuel),
		"id": str(chosen_record.get("id", ""))
	}


static func _active_l10n_provider(loc: Variant = null) -> Object:
	if loc != null and loc is Object and (loc as Object).has_method(&"t"):
		return loc as Object
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"t"):
			return inst as Object
	return null


static func _rule_t(l_prov: Object, key: String, params: Dictionary, fallback: String) -> String:
	if l_prov != null:
		var raw: String = str(l_prov.call(&"t", key, params))
		if not raw.is_empty() and not raw.begins_with("[MISSING:") and raw != key:
			return raw
	var out: String = fallback
	for k in params:
		out = out.replace("{" + str(k) + "}", str(params[k]))
	return out


## A node rule in the player's words (the editor, the fight screen, tooltips): "+12% art speed (quick arts)",
## "+10% damage beside sword arts", "holds until your health <= 50%". [param s] scales a benefit's number (F1).
## Resolves localized strings via [param loc] or the registered UI l10n provider (ADR-0006 zero UI import),
## falling back cleanly to canonical English when no localization provider is active.
static func rule_words(rule: Dictionary, polarity: String = "+", s: float = 1.0, loc: Variant = null) -> String:
	const _KEY_WORDS := {"damage_pct": "damage", "art_speed_pct": "art speed", "art_cost_pct": "art cost"}
	const _NAMES := {
		"hp_share": "health",
		"hp_missing_share": "health lost",
		"qi_share": "linh lực",
		"curses": "curses",
		"distinct_statuses": "statuses",
		"body_shield_share": "body shield",
		"since_hit": "seconds since you were hit",
		"buff_elements": "elemental buffs",
		"time": "the fight's time"
	}
	var l_prov: Object = _active_l10n_provider(loc)
	match str(rule.get("type", "")):
		"mod":
			var rk: String = str(rule.key)
			var val_s: String = "%+.0f%%" % scaled(float(rule.value), polarity, s, 1.0)
			var stat_s: String = _rule_t(
				l_prov, "ui.formation.rule.key." + rk, {}, str(_KEY_WORDS.get(rk, rk))
			)
			var sc: Array = Array(rule.get("scope", []))
			if sc.is_empty():
				return _rule_t(l_prov, "ui.formation.rule.mod", {"val": val_s, "stat": stat_s}, "{val} {stat}")
			var loc_tags: PackedStringArray = []
			for raw_tag in sc:
				var tg: String = str(raw_tag)
				loc_tags.append(_rule_t(l_prov, "ui.formation.rule.tag." + tg, {}, tg))
			return _rule_t(
				l_prov,
				"ui.formation.rule.mod_scoped",
				{"val": val_s, "stat": stat_s, "tags": ", ".join(loc_tags)},
				"{val} {stat} ({tags} arts)"
			)
		"adj_mod":
			var rk2: String = str(rule.key)
			var val_s2: String = "%+.0f%%" % scaled(float(rule.value), polarity, s, 1.0)
			var stat_s2: String = _rule_t(
				l_prov, "ui.formation.rule.key." + rk2, {}, str(_KEY_WORDS.get(rk2, rk2))
			)
			var tg2: String = str(rule.tag)
			var tag_s2: String = _rule_t(l_prov, "ui.formation.rule.tag." + tg2, {}, tg2)
			return _rule_t(
				l_prov,
				"ui.formation.rule.adj_mod",
				{"val": val_s2, "stat": stat_s2, "tag": tag_s2},
				"{val} {stat} beside {tag} arts"
			)
		"gate":
			var c: Dictionary = rule.cond
			var read: String = str(c.read)
			var val: float = float(c.value)
			if read.begins_with("cycle."):
				return _rule_t(
					l_prov,
					"ui.formation.rule.gate_cycle",
					{"pulse": int(val), "period": read.get_slice(".", 1)},
					"fires only on pulse {pulse} of every {period}"
				)
			var what: String = read.get_slice(".", 1) if read.contains(".") else read
			var metric_s: String = _rule_t(
				l_prov, "ui.formation.rule.read." + what, {}, str(_NAMES.get(what, what))
			)
			var num: String = String.num(val, 2)
			if num.contains("."):
				num = num.rstrip("0").rstrip(".")
			var shown: String = (
				("%.0f%%" % (val * 100.0))
				if what.ends_with("_share")
				else (_rule_t(l_prov, "ui.formation.rule.seconds", {"num": num}, "{num}s") if what == "time" else num)
			)
			var params := {"metric": metric_s, "op": str(c.op), "value": shown}
			if read.begins_with("own."):
				return _rule_t(l_prov, "ui.formation.rule.gate_own", params, "holds until your {metric} {op} {value}")
			if read.begins_with("foe."):
				return _rule_t(
					l_prov, "ui.formation.rule.gate_foe", params, "holds until the foe's {metric} {op} {value}"
				)
			return _rule_t(l_prov, "ui.formation.rule.gate", params, "holds until {metric} {op} {value}")
	return ""


## A read path's diagram (the character sheet, a practice fight, an event card's odds): compiles [param c]'s Set
## diagram into [param p] for a foreseen fight, laid by its preference, burning nothing. Returns the Breakdown lines.
static func compile_read(gd: GameData, db: WorldDB, c: Character, p: FighterProfile, sheet: StatSheet) -> Array:
	return compile_for(gd, db, c, p, sheet, FightRequest.Situation.FORESEEN, -1, [])


## [method compile_read] with what it did ([method compile_for_info]).
static func compile_read_info(
	gd: GameData, db: WorldDB, c: Character, p: FighterProfile, sheet: StatSheet
) -> Dictionary:
	return compile_for_info(gd, db, c, p, sheet, FightRequest.Situation.FORESEEN, -1, [])


## Power Rankings (the build includes the diagram, 2026-11-24; Q4b AC-GL-16): resolves the player's
## `diagram_preset_foreseen` (or `c.diagram` for NPCs and pre-migration saves) for a rating panel's build file,
## so worker processes apply it too ([method apply_payload]); a panel is a foreseen fight, laid by the lay
## preference, and burns nothing. {} when none is set or no longer owned.
static func panel_payload(gd: GameData, c: Character, sheet: StatSheet) -> Dictionary:
	if c == null:
		return {}
	var set: Dictionary = player_foreseen_preset(c) if c.is_player else c.diagram
	if set.is_empty() or not is_preset_owned(null, c, set):
		return {}
	var record: Dictionary = Dictionary(set.get("record", {}))
	if record.is_empty() and str(set.get("id", "")) != "":
		record = record_of(gd, str(set.id))
	if record.is_empty():
		return {}
	var l_eff: int = level_eff(
		gd,
		maxi(1, int(set.get("level", 1))),
		c.skill_level("tran_phap"),
		c.has_capability(15),
		int(record.get("max_level", 99))
	)
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = (
		int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) + (int(sheet.total("bonus_slots")) if sheet != null else 0)
	)
	var is_laid: bool = bool(set.get("lay", true))
	return {
		"record": record,
		"placement": Array(set.get("placement", [])),
		"level": l_eff,
		"slots": slots,
		"s":
		strength(gd, int(record.get("grade", 0)), l_eff, sheet.total("formation_power_pct") if sheet != null else 0.0),
		"share": share_of(gd, FightRequest.Situation.FORESEEN, is_laid),
		"laid": is_laid,
		"eff": sheet.total("reserve_eff_pct") if sheet != null else 0.0
	}


## Applies a [method panel_payload] to compiled profile [param p] (rule 3 and 9a checked against its own reservation).
static func apply_payload(gd: GameData, p: FighterProfile, pay: Dictionary) -> void:
	if pay.is_empty() or p == null:
		return
	var pay_lv: int = int(pay.level)
	var pay_pl: Array = Array(pay.placement)
	var occ_p: int = -1 if pay_pl.is_empty() else placed_count(pay.record, pay_pl, pay_lv, p)
	if bool(
		(
			can_set(
				pay.record,
				int(pay.slots),
				p.reserved,
				float(pay.eff),
				CombatConstants.from_game_data(gd).reserve_cap,
				pay_lv,
				occ_p
			)
			. ok
		)
	):
		apply(gd, p, pay.record, Array(pay.placement), float(pay.s), float(pay.share), float(pay.eff), int(pay.level))
		p.formation_standing = bool(pay.get("laid", float(pay.get("share", 0.0)) >= float(cfg(gd).share.laid) - 1e-6))


static func _is_npc_in_db(db: WorldDB, c: Character) -> bool:
	return (
		str(c.id) != ""
		and db.has_record("people", c.id)
		and not bool(db.peek_record("people", c.id).get("is_player", false))
	)


## Rule 9 and F2: prepares [param c]'s set diagram for a fight in [param situation]: in a foreseen fight (or any
## situation when [param diagram_always] holds, a-formation-that-walks) the owner lays it when [param lay] and the
## fuel is affordable (burnt as burn_formation, Formula H), else it is carried. [param level] is the effective level
## (rule 7). Returns {laid, share, fuel}; nothing is burnt when not laid.
static func prepare(
	gd: GameData,
	db: WorldDB,
	c: Character,
	diagram: Dictionary,
	level: int,
	situation: int,
	lay: bool = true,
	pay: bool = true,
	diagram_always: bool = false
) -> Dictionary:
	if diagram.is_empty():
		return {"laid": false, "share": 1.0, "fuel": 0}
	var need: int = fuel(gd, open_count(diagram, level), int(diagram.get("grade", 0)), level, c.realm_index)
	var purse: float = MoneyLedger.new(db).balance("npc:%s" % c.id) if _is_npc_in_db(db, c) else float(c.linh_thach)
	var laid: bool = lay and (situation == FightRequest.Situation.FORESEEN or diagram_always) and purse >= float(need)
	if laid and pay:
		pay_fuel(db, c, need)
	return {"laid": laid, "share": share_of(gd, situation, laid, diagram_always), "fuel": need if laid else 0}


## Rule 9: burns [param fuel] linh thạch of lay fuel as burn_formation (Formula H): an NPC from its own purse (rule 12),
## the player from the Character's.
static func pay_fuel(db: WorldDB, c: Character, fuel_lt: int) -> void:
	if _is_npc_in_db(db, c):
		MoneyLedger.new(db).burn("npc:%s" % c.id, fuel_lt, "formation")
	else:
		MoneyLedger.player_pay(db, c, "", fuel_lt, "formation")
