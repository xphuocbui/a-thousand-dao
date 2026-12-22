class_name SectAdmission
extends RefCounted
## Sect root admission (F20, rules 20c-20d) and seasonal intake fill (F21) for Sects & Missions
## (design/gdd/sects.md). All thresholds and score weights are read from sects_members.json under "admission".
##
## Ownership rule: purity p_x counts only elements and variants owned by the LinhCan (`lc.has(x)`). Road purity
## on an unowned element never passes an admission test or scores in intake fill.
##
## Usage:
## [codeblock]
## if not SectAdmission.admits_outer(gd, sect, character.linh_can):
##     var why: String = SectAdmission.refusal_reason(gd, sect, character.linh_can, "ngoai_mon")
## var res: Dictionary = SectAdmission.fill_claims(gd, sects, claims, pool, home_fn, kin_fn)
## [/codeblock]

const _PruningIndex = preload("res://src/gameplay/world/world_pruning_index.gd")
const EXEMPT_RANKS: Array[String] = ["khach_khanh", "tap_dich"]
const CORE_RANKS: Array[String] = ["noi_mon", "chan_truyen", "chap_su", "truong_lao", "thai_thuong"]


## Returns the "admission" config dictionary from sects_members.json.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file("sects_members").get("admission", {})


## Returns the canonical element and variant IDs of [param sect]'s lineage, in lineage order.
## Reads `lineage_elements` first (even when empty), then `lineage.elements`, then `leans` (normalizing English
## names via world_generation.json's continent.element_names), else `[]`.
static func elements_of(gd: GameData, sect: Dictionary) -> Array:
	var raw_list: Array
	if sect.has("lineage_elements"):
		raw_list = Array(sect["lineage_elements"])
	elif sect.get("lineage") is Dictionary and Dictionary(sect["lineage"]).has("elements"):
		raw_list = Array(Dictionary(sect["lineage"])["elements"])
	elif sect.has("leans"):
		raw_list = Array(sect["leans"])
	else:
		return []
	var names: Dictionary = gd.world_gen().get("continent", {}).get("element_names", {})
	var out: Array = []
	for item in raw_list:
		var id: String = _normalize_id(gd, str(item), names)
		if id != "" and not out.has(id):
			out.append(id)
	return out


## Returns true when [param sect] has no lineage elements (rule 20d: admits any root).
static func is_no_lean(gd: GameData, sect: Dictionary) -> bool:
	return elements_of(gd, sect).is_empty()


## Returns the base element IDs of [param sect]'s lineage, preserving lineage order.
static func base_elements_of(gd: GameData, sect: Dictionary) -> Array:
	return elements_of(gd, sect).filter(func(id): return not gd.element(str(id)).is_empty())


## Returns the variant IDs of [param sect]'s lineage, preserving lineage order.
static func variants_of(gd: GameData, sect: Dictionary) -> Array:
	return elements_of(gd, sect).filter(func(id): return not gd.variant(str(id)).is_empty())


## Returns the canonical accepted variant IDs of [param sect] (`accepted_variants`), preserving order.
## Normalizes canonical variant IDs or English names via world_generation.json's continent.element_names.
static func accepted_variants_of(gd: GameData, sect: Dictionary) -> Array:
	var raw_v: Variant = sect.get("accepted_variants", null)
	if not (raw_v is Array):
		return []
	var names: Dictionary = gd.world_gen().get("continent", {}).get("element_names", {})
	var out: Array = []
	for item in raw_v as Array:
		var id: String = _normalize_id(gd, str(item), names)
		if id != "" and not gd.variant(id).is_empty() and not out.has(id):
			out.append(id)
	return out


## Owned purity of element or variant [param id] on [param lc]; 0.0 when unowned (road purity alone never counts).
static func owned_purity(lc: LinhCan, id: String) -> float:
	return lc.purity(id) if (lc != null and id != "" and lc.has(id)) else 0.0


## F20 outer-disciple admission test: passes for a no-lean sect, or if any lineage base element has owned purity
## >= admit_min, or if any lineage or accepted variant is owned with purity > 0.
static func admits_outer(gd: GameData, sect: Dictionary, lc: LinhCan) -> bool:
	var elems: Array = elements_of(gd, sect)
	if elems.is_empty():
		return true
	if lc == null:
		return false
	var min_p: float = float(cfg(gd).get("admit_min", 30))
	for id in elems:
		var s: String = str(id)
		if not gd.element(s).is_empty():
			if owned_purity(lc, s) >= min_p:
				return true
		elif not gd.variant(s).is_empty() and owned_purity(lc, s) > 0.0:
			return true
	for av in accepted_variants_of(gd, sect):
		if owned_purity(lc, str(av)) > 0.0:
			return true
	return false


## F20 core-rank admission test (`core_ok(t, var_min)`): passes for a no-lean sect; for a base lineage requires
## `b1 >= t`; for a convergence-variant lineage requires `b1 >= t` or `v1 >= var_min`; for other variant lineages
## requires `v1 >= var_min`. Also passes if [param lc] owns any variant in `accepted_variants_of` with
## `purity >= var_min`. Defaults `t` to `admit_core` when [param base_min] < 0.
static func admits_core(
	gd: GameData, sect: Dictionary, lc: LinhCan, base_min: float = -1.0, var_min: float = 1.0
) -> bool:
	if elements_of(gd, sect).is_empty():
		return true
	if lc == null:
		return false
	var c: Dictionary = cfg(gd)
	var t: float = float(c.get("admit_core", 45)) if base_min < 0.0 else base_min
	var bases: Array = base_elements_of(gd, sect)
	var vars: Array = variants_of(gd, sect)
	var b1: String = str(bases[0]) if not bases.is_empty() else ""
	var passed: bool
	if vars.is_empty():
		passed = b1 != "" and owned_purity(lc, b1) >= t
	else:
		var v1: String = str(vars[0])
		var has_v1: bool = lc.has(v1) and lc.purity(v1) >= var_min
		passed = (
			((b1 != "" and owned_purity(lc, b1) >= t) or has_v1)
			if Array(c.get("convergence_variants", [])).has(v1)
			else has_v1
		)
	if passed:
		return true
	for av in accepted_variants_of(gd, sect):
		var avs: String = str(av)
		if lc.has(avs) and lc.purity(avs) >= var_min:
			return true
	return false


## F20 sect-head admission test: `core_ok(head_min, head_min)`.
static func admits_head(gd: GameData, sect: Dictionary, lc: LinhCan) -> bool:
	var h: float = float(cfg(gd).get("head_min", 50))
	return admits_core(gd, sect, lc, h, h)


## F20 / rule 20c admission test dispatched by [param rank]. Any non-empty [param exception], guest elder
## (`khach_khanh`), or servant (`tap_dich`) skips the root test.
static func admits_for_rank(gd: GameData, sect: Dictionary, lc: LinhCan, rank: String, exception: String = "") -> bool:
	if exception != "" or EXEMPT_RANKS.has(rank):
		return true
	if rank == "ngoai_mon":
		return admits_outer(gd, sect, lc)
	if rank == "tong_chu":
		return admits_head(gd, sect, lc)
	return admits_core(gd, sect, lc)


## Returns `""` if [param lc] passes admission to [param sect] at [param rank], otherwise a player-facing refusal
## reason such as `"root: needs Water 30 or Ice"` (AC-SM-67).
static func refusal_reason(gd: GameData, sect: Dictionary, lc: LinhCan, rank: String = "ngoai_mon") -> String:
	if admits_for_rank(gd, sect, lc, rank):
		return ""
	var c: Dictionary = cfg(gd)
	var bases: Array = base_elements_of(gd, sect)
	var vars: Array = variants_of(gd, sect)
	var acc_vars: Array = accepted_variants_of(gd, sect)
	var parts := PackedStringArray()
	if rank == "ngoai_mon":
		var min_p: int = int(c.get("admit_min", 30))
		for b in bases:
			parts.append("%s %d" % [_english_name(gd, str(b)), min_p])
		for v in vars:
			parts.append(_english_name(gd, str(v)))
		for av in acc_vars:
			if not vars.has(av):
				parts.append(_english_name(gd, str(av)))
	else:
		var b1: String = str(bases[0]) if not bases.is_empty() else ""
		var is_head: bool = rank == "tong_chu"
		var req_p: int = int(c.get("head_min", 50)) if is_head else int(c.get("admit_core", 45))
		if vars.is_empty():
			if b1 != "":
				parts.append("%s %d" % [_english_name(gd, b1), req_p])
		else:
			var v1: String = str(vars[0])
			if Array(c.get("convergence_variants", [])).has(v1) and b1 != "":
				parts.append("%s %d" % [_english_name(gd, b1), req_p])
			parts.append("%s %d" % [_english_name(gd, v1), req_p] if is_head else _english_name(gd, v1))
		for av in acc_vars:
			if vars.is_empty() or str(vars[0]) != str(av):
				parts.append("%s %d" % [_english_name(gd, str(av)), req_p] if is_head else _english_name(gd, str(av)))
	return "root: needs %s" % " or ".join(parts)


## Returns the thiên phú talent key a no-lean sect recruits by (`recruit_by.talent`), or `""` if unset.
static func recruit_talent(sect: Dictionary) -> String:
	var rb: Variant = sect.get("recruit_by", {})
	return str(rb.get("talent", "")) if rb is Dictionary else ""


## Returns true if [param sect] prefers members' kin (`recruit_by.kin`).
static func recruit_kin(sect: Dictionary) -> bool:
	var rb: Variant = sect.get("recruit_by", {})
	return bool(rb.get("kin", false)) if rb is Dictionary else false


## F21 candidate quality term `q`: for a no-lean sect, the candidate's `recruit_by.talent` value; for a lean sect,
## `variant_bonus + max(owned variant purity)` if any lineage or accepted variant is owned, else `max(owned base purity)`.
static func candidate_q(gd: GameData, sect: Dictionary, lc: LinhCan, thien_phu: Dictionary) -> float:
	if is_no_lean(gd, sect):
		var talent: String = recruit_talent(sect)
		return float(thien_phu.get(talent, 0.0)) if talent != "" else 0.0
	if lc == null:
		return 0.0
	var has_v: bool = false
	var best_v: float = 0.0
	var all_vars: Array = variants_of(gd, sect)
	for av in accepted_variants_of(gd, sect):
		if not all_vars.has(av):
			all_vars.append(av)
	for v in all_vars:
		var vid: String = str(v)
		if lc.has(vid):
			var p: float = lc.purity(vid)
			if not has_v or p > best_v:
				best_v = p
				has_v = true
	if has_v:
		return float(cfg(gd).get("variant_bonus", 100)) + best_v
	var best_b: float = 0.0
	for b in base_elements_of(gd, sect):
		if lc.has(str(b)):
			best_b = maxf(best_b, lc.purity(str(b)))
	return best_b


## F21 candidate intake score: `kin_bonus * kin + home_bonus * home + q`, where `kin` applies only if [param sect]
## recruits by kin.
static func candidate_score(
	gd: GameData, sect: Dictionary, lc: LinhCan, thien_phu: Dictionary, is_kin: bool, is_home: bool
) -> float:
	var c: Dictionary = cfg(gd)
	var total: float = candidate_q(gd, sect, lc, thien_phu)
	if is_kin and recruit_kin(sect):
		total += float(c.get("kin_bonus", 1000))
	if is_home:
		total += float(c.get("home_bonus", 500))
	return total


## F21 seasonal intake fill: iterates [param sects_in_order], admitting up to `claims[sect.id]` remaining pool
## members who pass `admits_outer`, ordered by descending `candidate_score` with ties broken by ascending `str(p.id)`.
## Optional [param home_fn] and [param kin_fn] are called as `(sect, person) -> bool`.
## Returns `{"admitted": {sect_id: [person...]}, "loose": [person...]}` partitioning [param pool].
static func fill_claims(
	gd: GameData,
	sects_in_order: Array,
	claims: Dictionary,
	pool: Array,
	home_fn: Callable = Callable(),
	kin_fn: Callable = Callable()
) -> Dictionary:
	var n: int = pool.size()
	var pids := PackedStringArray()
	pids.resize(n)
	var lcs: Array[LinhCan] = []
	lcs.resize(n)
	var tps: Array[Dictionary] = []
	tps.resize(n)
	for i in n:
		var p: Variant = pool[i]
		pids[i] = _person_id(p)
		lcs[i] = _person_lc(p)
		tps[i] = _person_tp(p)
	var c: Dictionary = cfg(gd)
	var min_p: float = float(c.get("admit_min", 30))
	var var_bonus: float = float(c.get("variant_bonus", 100))
	var kin_bonus: float = float(c.get("kin_bonus", 1000))
	var home_bonus: float = float(c.get("home_bonus", 500))
	var has_home: bool = home_fn.is_valid()
	var has_kin: bool = kin_fn.is_valid()
	var lookup: Dictionary = _PruningIndex.get_lineage_lookup(gd)
	var admitted := {}
	var taken := PackedByteArray()
	taken.resize(n)
	var remaining: int = n
	for s in sects_in_order:
		var sect: Dictionary = s
		var sid: String = str(sect.get("id", sect.get("key", "")))
		var picked: Array = []
		admitted[sid] = picked
		var want: int = int(claims.get(sid, 0))
		if want <= 0 or remaining <= 0:
			continue
		var meta: Dictionary = _PruningIndex.sect_admission_meta(gd, sect, lookup)
		var no_lean: bool = bool(meta["no_lean"])
		var bases: PackedStringArray = meta["bases"]
		var vars: PackedStringArray = meta["vars"]
		var talent: String = str(meta["talent"])
		var rec_kin: bool = bool(meta["rec_kin"]) and has_kin
		var top_cap: int = mini(want, remaining)
		var top_idx := PackedInt32Array()
		var top_sc := PackedFloat64Array()
		var top_pid := PackedStringArray()
		top_idx.resize(top_cap)
		top_sc.resize(top_cap)
		top_pid.resize(top_cap)
		var top_len: int = 0
		for i in n:
			if taken[i] == 1:
				continue
			var q: float = 0.0
			if no_lean:
				q = float(tps[i].get(talent, 0.0)) if talent != "" else 0.0
			else:
				var lc_i: LinhCan = lcs[i]
				if lc_i == null:
					continue
				var els: Dictionary = lc_i.elements
				var vmap: Dictionary = lc_i.variants
				var rmap: Dictionary = lc_i.road
				var has_road: bool = not rmap.is_empty()
				var passed: bool = false
				var has_v: bool = false
				var best_v: float = 0.0
				for vs in vars:
					if vmap.has(vs) or els.has(vs):
						var vp: float = float(els[vs] if els.has(vs) else vmap[vs]) + (float(rmap.get(vs, 0.0)) if has_road else 0.0)
						passed = passed or vp > 0.0
						if not has_v or vp > best_v:
							best_v = vp
							has_v = true
				var best_b: float = 0.0
				for bs in bases:
					if els.has(bs) or vmap.has(bs):
						var bp: float = float(els[bs] if els.has(bs) else vmap[bs]) + (float(rmap.get(bs, 0.0)) if has_road else 0.0)
						passed = passed or bp >= min_p
						if bp > best_b:
							best_b = bp
				if not passed:
					continue
				q = (var_bonus + best_v) if has_v else best_b
			var sc: float = (
				q
				+ (kin_bonus if (rec_kin and bool(kin_fn.call(sect, pool[i]))) else 0.0)
				+ (home_bonus if (has_home and bool(home_fn.call(sect, pool[i]))) else 0.0)
			)
			var pid_i: String = pids[i]
			if top_len == top_cap and (sc < top_sc[top_len - 1] or (sc == top_sc[top_len - 1] and pid_i >= top_pid[top_len - 1])):
				continue
			if top_len < top_cap:
				top_len += 1
			var pos: int = top_len - 1
			while pos > 0 and (sc > top_sc[pos - 1] or (sc == top_sc[pos - 1] and pid_i < top_pid[pos - 1])):
				top_idx[pos] = top_idx[pos - 1]
				top_sc[pos] = top_sc[pos - 1]
				top_pid[pos] = top_pid[pos - 1]
				pos -= 1
			top_idx[pos] = i
			top_sc[pos] = sc
			top_pid[pos] = pid_i
		for k in top_len:
			var idx: int = top_idx[k]
			taken[idx] = 1
			remaining -= 1
			picked.append(pool[idx])
	var loose: Array = []
	for i in n:
		if taken[i] == 0:
			loose.append(pool[i])
	return {"admitted": admitted, "loose": loose}


static func _normalize_id(gd: GameData, raw: String, names: Dictionary) -> String:
	return _PruningIndex.normalize_elem_id(gd, raw, names)


static func _english_name(gd: GameData, id: String) -> String:
	if id == "hon_don":
		return "Chaos"
	var e: Dictionary = gd.element(id)
	if not e.is_empty():
		return str(e.get("name_en", e.get("name", id)))
	var v: Dictionary = gd.variant(id)
	return str(v.get("name_en", v.get("name", id))) if not v.is_empty() else id


static func _person_id(p: Variant) -> String:
	return str(p.get("id", "")) if p is Dictionary else (str(p.get("id")) if p is Object else str(p))


static func _person_lc(p: Variant) -> LinhCan:
	var raw: Variant = p.get("linh_can", null) if p is Dictionary else (p.get("linh_can") if p is Object else null)
	if raw is LinhCan:
		return raw as LinhCan
	return LinhCan.from_dict(raw) if raw is Dictionary else LinhCan.new()


static func _person_tp(p: Variant) -> Dictionary:
	var raw: Variant = p.get("thien_phu", {}) if p is Dictionary else (p.get("thien_phu") if p is Object else null)
	return raw if raw is Dictionary else {}
