class_name BuildGeneratorCanonCache
extends RefCounted
## WeakRef-keyed read-only canon technique index and fast selector for [BuildGenerator].
## Pre-filters non-forbidden, non-`gen_`/`dia_` templates and precomputes static ability,
## stance, root-gate, passive/bonus, tag/element bitmask, and harmony cycle fields so
## synergistic template selection visits only eligible `(tech_kind, tier, element)` buckets
## in exact original template order with identical scores, tie-breaking, and RNG draws.
## Holds only [WeakRef] pointers to [GameData] (with [method GameData.is_frozen] fast path
## and backing-dictionary [method is_same] checks), zero [WorldDB] access, and zero runtime
## back-references to [BuildGenerator].

const _NativeDaoDoAllocator = preload("res://src/gameplay/dao_do/native_dao_do_allocator.gd")

# Must match BuildGenerator's _AF_* bit positions stored in _alloc_lib_meta(gd)["arts"][aid]["flags"].
const _AF_HEAL: int = 1 << 0
const _AF_CURSE: int = 1 << 1
const _AF_STATUS: int = 1 << 2
const _AF_SUMMON: int = 1 << 4
const _AF_SONG: int = 1 << 13
const _AF_BOW: int = 1 << 15

# Static ability flags on precomputed block_abs entries.
const _ABF_ROOTED_FORM: int = 1 << 0
const _ABF_THORN_RAIN: int = 1 << 1
const _ABF_HANDLE_EAST: int = 1 << 2
const _ABF_REMNANT: int = 1 << 3
const _ABF_NON_METAL: int = 1 << 4
const _ABF_OTHER_SONG: int = 1 << 5

# Static passive/bonus flags on precomputed template entries.
const _PF_BLOCK: int = 1 << 0
const _PF_BOW_SCOPE: int = 1 << 1
const _PF_NEED_HEAL: int = 1 << 2
const _PF_NEED_CURSE: int = 1 << 3
const _PF_NEED_STATUS: int = 1 << 4
const _PF_NEED_COMP: int = 1 << 5

const _COEXISTING_STANCE_IDS := {
	"the-pot-is-finished": true,
	"rooted-form": true,
	"haze-field": true,
	"pine-against-the-wind": true,
	"deep-winter-form": true,
	"eighth-month-snow": true,
}

const _CANON_TO_VN_ROOT := {
	"metal": "kim", "kim": "kim",
	"wood": "moc", "moc": "moc",
	"water": "thuy", "thuy": "thuy",
	"fire": "hoa", "hoa": "hoa",
	"earth": "tho", "tho": "tho",
	"thunder": "loi", "loi": "loi", "lightning": "loi",
	"light": "quang", "quang": "quang",
	"ice": "bang", "bang": "bang", "cold": "bang", "frost": "bang",
	"dark": "am", "am": "am", "shadow": "am", "darkness": "am",
	"wind": "phong", "phong": "phong",
	"chaos": "hon_don", "hon_don": "hon_don",
	"blood": "huyet", "huyet": "huyet",
}

const _MAX_CACHE_ENTRIES: int = 64
static var _cache: Dictionary = {}


## Prunes dead [WeakRef] entries from the canon template index cache.
static func prune_all() -> void:
	var dead: Array = []
	for k in _cache:
		var v: Variant = _cache[k]
		if not (v is Dictionary) or not ((v as Dictionary).get("_wr") is WeakRef) or ((v as Dictionary)["_wr"] as WeakRef).get_ref() == null:
			dead.append(k)
	for k in dead:
		_cache.erase(k)
	if _cache.size() >= _MAX_CACHE_ENTRIES:
		_cache.clear()


static func _as_arr(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _popcount32(x: int) -> int:
	var v: int = x & 0xFFFFFFFF
	var cnt: int = 0
	while v != 0:
		v &= v - 1
		cnt += 1
	return cnt


static func _is_effect_forbidden_in(effs: Dictionary, ef_name: String) -> bool:
	if ef_name == "" or effs.is_empty():
		return false
	var rec: Variant = effs.get(ef_name, null)
	if rec == null:
		rec = effs.get(ef_name.split(" (")[0], null)
	return rec is Dictionary and not bool((rec as Dictionary).get("npc", true))


static func _is_record_npc_forbidden(effs: Dictionary, rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	if not bool(rec.get("npc", true)):
		return true
	var ef_single: String = str(rec.get("effect", ""))
	if ef_single != "" and _is_effect_forbidden_in(effs, ef_single):
		return true
	for ef in rec.get("effects", []):
		if _is_effect_forbidden_in(effs, str(ef.get("name", "")) if ef is Dictionary else str(ef)):
			return true
	return false


static func _states_can_coexist(s1: Dictionary, s2: Dictionary) -> bool:
	var g1: String = str(s1.get("stance_group", "")).strip_edges()
	var g2: String = str(s2.get("stance_group", "")).strip_edges()
	if g1 != "" and g2 != "" and g1 == g2:
		return false
	var cw1_v: Variant = s1.get("coexists_with", null)
	var cw2_v: Variant = s2.get("coexists_with", null)
	if (cw1_v is bool and bool(cw1_v)) or str(cw1_v) == "*" or (cw2_v is bool and bool(cw2_v)) or str(cw2_v) == "*":
		return true
	var id1: String = str(s1.get("id", ""))
	var id2: String = str(s2.get("id", ""))
	if id2 != "":
		if cw1_v is Array and (cw1_v as Array).has(id2):
			return true
		if cw1_v is String and str(cw1_v) == id2:
			return true
	if id1 != "":
		if cw2_v is Array and (cw2_v as Array).has(id1):
			return true
		if cw2_v is String and str(cw2_v) == id1:
			return true
	if g1 != "" and g2 != "" and g1 != g2:
		return true
	return false


static func _harmony_cidxs_for(gd: GameData, cycle_idx: Dictionary, el_to_cidxs: Dictionary, id: String) -> PackedInt32Array:
	if el_to_cidxs.has(id):
		return el_to_cidxs[id] as PackedInt32Array
	var out := PackedInt32Array()
	if not cycle_idx.is_empty():
		for h_el in CongPhap.harmony_elements(gd, id):
			var hs: String = str(h_el)
			if cycle_idx.has(hs):
				var ci: int = int(cycle_idx[hs])
				if not out.has(ci):
					out.append(ci)
	el_to_cidxs[id] = out
	return out


static func _build_block_art_meta(
	a: Dictionary, aid: String, am: Dictionary
) -> Dictionary:
	var tm: int = int(am.get("tags_mask", 0))
	var em: int = int(am.get("el_mask", 0))
	var af: int = int(am.get("flags", 0))
	var ab_flags: int = 0
	if aid == "rooted-form":
		ab_flags |= _ABF_ROOTED_FORM
	elif aid == "thorn-rain":
		ab_flags |= _ABF_THORN_RAIN
	if aid == "the-handle-points-east":
		ab_flags |= _ABF_HANDLE_EAST
	elif (tm & _NativeDaoDoAllocator.TAG_METAL) == 0:
		ab_flags |= _ABF_NON_METAL
	if aid == "remnant-next-movement":
		ab_flags |= _ABF_REMNANT
	elif (af & _AF_SONG) != 0:
		ab_flags |= _ABF_OTHER_SONG
	var tags_lower := PackedStringArray()
	var is_stance: bool = false
	for tg in _as_arr(a.get("tags")):
		var tgs: String = str(tg).strip_edges().to_lower()
		tags_lower.append(tgs)
		if tgs == "stance":
			is_stance = true
	var stance_state: Dictionary = {}
	if is_stance and not _COEXISTING_STANCE_IDS.has(aid):
		for st_v in _as_arr(a.get("states")):
			if st_v is Dictionary and str((st_v as Dictionary).get("id", "")) != "":
				stance_state = st_v as Dictionary
				break
	var req_vks := PackedStringArray()
	var req: Dictionary = _as_dict(a.get("requires"))
	var rh_v: Variant = req.get("root_has", null)
	var rh_arr: Array = [rh_v] if rh_v is String else _as_arr(rh_v)
	for req_el_v in rh_arr:
		var req_el: String = str(req_el_v).strip_edges().to_lower()
		if req_el != "":
			req_vks.append(str(_CANON_TO_VN_ROOT.get(req_el, req_el)))
	return {
		"tm": tm, "em": em, "af": af, "ab_flags": ab_flags,
		"tags_lower": tags_lower, "stance_state": stance_state, "req_vks": req_vks,
	}


static func _compute_p_flags(pass_arr: Array, bonus_arr: Array) -> int:
	var p_flags: int = 0
	for mod_arr in [pass_arr, bonus_arr]:
		for mv in mod_arr:
			if not (mv is Dictionary):
				continue
			var md: Dictionary = mv as Dictionary
			var mk: String = str(md.get("key", md.get("stat", "")))
			if (mk == "block_rating" or mk == "block_pct" or mk == "block") and float(md.get("value", 0.0)) > 0.0:
				p_flags |= _PF_BLOCK
				break
		if (p_flags & _PF_BLOCK) != 0:
			break
	var p_heal: float = 0.0
	var p_curse: float = 0.0
	var p_status: float = 0.0
	for pv in pass_arr:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var psc: Array = _as_arr(pd.get("scope"))
		var pk: String = str(pd.get("key", pd.get("stat", "")))
		var pval: float = float(pd.get("value", 0.0))
		if (p_flags & _PF_BOW_SCOPE) == 0:
			for sc_v in psc:
				if str(sc_v).strip_edges().to_lower() == "bow":
					p_flags |= _PF_BOW_SCOPE
					break
		if pk.begins_with("companion_"):
			p_flags |= _PF_NEED_COMP
		elif psc.is_empty():
			if pk == "healing_pct":
				p_heal += pval
			elif pk == "curse_effect_pct":
				p_curse += pval
			elif pk == "status_duration_pct":
				p_status += pval
	if p_heal >= 10.0:
		p_flags |= _PF_NEED_HEAL
	if p_curse >= 15.0:
		p_flags |= _PF_NEED_CURSE
	if p_status >= 25.0:
		p_flags |= _PF_NEED_STATUS
	return p_flags


static func _get_index(gd: GameData, meta: Dictionary) -> Dictionary:
	var reg: DataRegistry = gd.registry
	var cp_file: Dictionary = gd.cong_phap_file()
	var raw_tpls: Array = _as_arr(cp_file.get("templates"))
	var clib: Dictionary = gd.file("combat_library") if (reg != null and reg.has_file("combat_library")) else {}
	var cfx: Dictionary = gd.file("combat_effects") if (reg != null and reg.has_file("combat_effects")) else {}
	var ceng: Dictionary = gd.file("combat_engine") if (reg != null and reg.has_file("combat_engine")) else {}
	var el_file: Dictionary = gd.elements_file() if (reg != null and reg.has_file("character_elements")) else {}
	var gid: int = gd.get_instance_id()
	var frz: bool = gd.is_frozen()
	var hit: Variant = _cache.get(gid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("_wr")
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), gd):
			if frz and bool(hd.get("frozen", false)):
				return hd
			if (
				is_same(hd.get("reg"), reg)
				and is_same(hd.get("cp_ref"), cp_file)
				and int(hd.get("tpl_count", -1)) == raw_tpls.size()
				and is_same(hd.get("clib_ref"), clib)
				and is_same(hd.get("cfx_ref"), cfx)
				and is_same(hd.get("ceng_ref"), ceng)
				and is_same(hd.get("el_ref"), el_file)
				and is_same(hd.get("meta_ref"), meta)
			):
				return hd
	var cfx_effs: Dictionary = _as_dict(cfx.get("effects"))
	var lib_arts: Dictionary = _as_dict(clib.get("arts"))
	var arts_meta: Dictionary = _as_dict(meta.get("arts"))
	var h_cfg: Dictionary = _as_dict(cp_file.get("harmony"))
	var cycle: Array = gd.element_cycle()
	var cycle_size: int = cycle.size()
	var cycle_idx: Dictionary = {}
	for ci in cycle_size:
		var cs: String = str(cycle[ci])
		if not cycle_idx.has(cs):
			cycle_idx[cs] = ci
	var el_to_cidxs: Dictionary = {}
	var first_tpl_by_id: Dictionary = {}
	for raw_t0 in raw_tpls:
		if raw_t0 is Dictionary:
			var t0: Dictionary = raw_t0 as Dictionary
			var id0: String = str(t0.get("id", ""))
			if id0 != "" and not first_tpl_by_id.has(id0):
				first_tpl_by_id[id0] = t0
	var block_art_cache: Dictionary = {}
	var entries: Array = []
	var by_kind_tier: Dictionary = {}
	var by_kind_tier_sets: Dictionary = {}
	for raw_t in raw_tpls:
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		if tid == "" or tid.begins_with("gen_") or tid.begins_with("dia_"):
			continue
		if bool(t.get("forbidden", false)) or _is_record_npc_forbidden(cfx_effs, t):
			continue
		var raw_abs: Array = _as_arr(t.get("abilities"))
		var min_ul: int = 2147483647
		var score_abs: Array = []
		for ab_v in raw_abs:
			if ab_v is Dictionary:
				var ab: Dictionary = ab_v as Dictionary
				var ul: int = int(ab.get("unlock_layer", 1))
				if ul < min_ul:
					min_ul = ul
				var s_aid: String = str(ab.get("ability_id", ""))
				var s_am: Dictionary = _as_dict(arts_meta.get(s_aid))
				score_abs.append({"ul": ul, "tm": int(s_am.get("tags_mask", 0)), "em": int(s_am.get("el_mask", 0))})
		if score_abs.is_empty():
			continue
		var tkind: String = str(t.get("tech_kind", ""))
		var t_tier: int = int(t.get("tier", 0))
		var layers: int = maxi(1, int(t.get("layers", 1)))
		var block_tid: String = str(t.get("tech_id", t.get("id", "")))
		var tpl: Dictionary = _as_dict(first_tpl_by_id.get(block_tid))
		var abs_arr: Array = raw_abs if not raw_abs.is_empty() else _as_arr(tpl.get("abilities"))
		var pass_arr: Array = _as_arr(t.get("passives"))
		if pass_arr.is_empty() and not tpl.is_empty():
			pass_arr = _as_arr(tpl.get("passives"))
		var bonus_arr: Array = _as_arr(t.get("bonuses"))
		if bonus_arr.is_empty() and not tpl.is_empty():
			bonus_arr = _as_arr(tpl.get("bonuses"))
		var block_abs: Array = []
		for ab_v2 in abs_arr:
			if not (ab_v2 is Dictionary):
				continue
			var ab2: Dictionary = ab_v2 as Dictionary
			var aid2: String = str(ab2.get("ability_id", ""))
			if aid2 == "" or not lib_arts.has(aid2) or not (lib_arts[aid2] is Dictionary):
				continue
			var bmeta: Dictionary
			if block_art_cache.has(aid2):
				bmeta = block_art_cache[aid2] as Dictionary
			else:
				bmeta = _build_block_art_meta(lib_arts[aid2] as Dictionary, aid2, _as_dict(arts_meta.get(aid2)))
				block_art_cache[aid2] = bmeta
			block_abs.append({"ul": int(ab2.get("unlock_layer", 1)), "m": bmeta})
		var is_adapted: bool = bool(t.get("adapted_copy", false))
		var names_ps := PackedStringArray()
		var unique_els := PackedStringArray()
		var seen_el: Dictionary = {}
		for nv in _as_arr(t.get("names")):
			var ns: String = str(nv)
			names_ps.append(ns)
			if not seen_el.has(ns):
				seen_el[ns] = true
				unique_els.append(ns)
		var always_usable: bool = is_adapted or names_ps.is_empty()
		var harmony_cidxs := PackedInt32Array()
		if tkind == "secret" and not names_ps.is_empty() and cycle_size > 0:
			for ns2 in unique_els:
				for hci in _harmony_cidxs_for(gd, cycle_idx, el_to_cidxs, ns2):
					if not harmony_cidxs.has(hci):
						harmony_cidxs.append(hci)
		var e_idx: int = entries.size()
		entries.append({
			"id": tid,
			"block_tid": block_tid,
			"tkind": tkind,
			"tier": t_tier,
			"layers": layers,
			"min_ul": min_ul,
			"is_adapted": is_adapted,
			"multi_el": (not always_usable) and unique_els.size() > 1,
			"names": names_ps,
			"block_abs": block_abs,
			"score_abs": score_abs,
			"p_flags": _compute_p_flags(pass_arr, bonus_arr),
			"harmony_cidxs": harmony_cidxs,
		})
		if not by_kind_tier.has(tkind):
			by_kind_tier[tkind] = {}
			by_kind_tier_sets[tkind] = {}
		var tier_map: Dictionary = by_kind_tier[tkind] as Dictionary
		if not tier_map.has(t_tier):
			tier_map[t_tier] = {"neutral": [], "by_el": {}}
			(by_kind_tier_sets[tkind] as Dictionary)[t_tier] = true
		var bucket: Dictionary = tier_map[t_tier] as Dictionary
		if always_usable:
			(bucket["neutral"] as Array).append(e_idx)
		else:
			var by_el: Dictionary = bucket["by_el"] as Dictionary
			for uel in unique_els:
				if not by_el.has(uel):
					by_el[uel] = []
				(by_el[uel] as Array).append(e_idx)
	var by_kind_tiers: Dictionary = {}
	for tk_k in by_kind_tier_sets:
		var tlist: Array = (by_kind_tier_sets[tk_k] as Dictionary).keys()
		tlist.sort()
		var ps_tiers := PackedInt32Array()
		ps_tiers.resize(tlist.size())
		for ti in tlist.size():
			ps_tiers[ti] = int(tlist[ti])
		by_kind_tiers[tk_k] = ps_tiers
	var out := {
		"_wr": weakref(gd), "frozen": frz, "reg": reg,
		"cp_ref": cp_file, "tpl_count": raw_tpls.size(),
		"clib_ref": clib, "cfx_ref": cfx, "ceng_ref": ceng, "el_ref": el_file, "meta_ref": meta,
		"cycle_size": cycle_size, "cycle_idx": cycle_idx, "el_to_cidxs": el_to_cidxs,
		"h_gen": float(h_cfg.get("main_generates", 1.0)),
		"h_neutral": float(h_cfg.get("neutral", 1.0)),
		"h_over": float(h_cfg.get("overcoming", 1.0)),
		"entries": entries, "by_kind_tiers": by_kind_tiers, "by_kind_tier": by_kind_tier,
	}
	prune_all()
	_cache[gid] = out
	return out


static func _entry_blocked(
	e: Dictionary,
	lc: LinhCan,
	cap_layer: int,
	existing_art_ids: Dictionary,
	existing_stances: Array,
	has_handle_east: bool,
	has_non_metal_art: bool,
	has_remnant_unprotected: bool,
	has_protect_counter: bool,
	has_song_art: bool,
	forbid_block: bool,
	has_cham_no_bow: bool,
	only_mask: int,
	only_raw: PackedStringArray,
	forbidden_el_mask: int,
	ctx_has_heal: bool,
	ctx_has_curse: bool,
	ctx_has_status: bool,
	ctx_has_companion: bool
) -> bool:
	var p_flags: int = int(e["p_flags"])
	if forbid_block and (p_flags & _PF_BLOCK) != 0:
		return true
	if has_cham_no_bow and (p_flags & _PF_BOW_SCOPE) != 0:
		return true
	var is_adapted: bool = bool(e["is_adapted"])
	var has_only_raw: bool = not only_raw.is_empty()
	var cand_stances: Array = []
	var cand_af: int = 0
	var cand_has_remnant: bool = false
	var cand_has_other_song: bool = false
	var cand_has_handle_east: bool = false
	var cand_has_non_metal: bool = false
	for ab_v in e["block_abs"] as Array:
		var ab: Dictionary = ab_v as Dictionary
		if cap_layer < int(ab["ul"]):
			continue
		var bm: Dictionary = ab["m"] as Dictionary
		var tm: int = int(bm["tm"])
		var em: int = int(bm["em"])
		var af: int = int(bm["af"])
		var abf: int = int(bm["ab_flags"])
		cand_af |= af
		if ((abf & _ABF_ROOTED_FORM) != 0 and existing_art_ids.has("thorn-rain")) or ((abf & _ABF_THORN_RAIN) != 0 and existing_art_ids.has("rooted-form")):
			return true
		var st_new: Dictionary = bm["stance_state"] as Dictionary
		if not st_new.is_empty():
			if existing_stances.size() + cand_stances.size() >= 2:
				return true
			for st_old in existing_stances:
				if not _states_can_coexist(st_old as Dictionary, st_new):
					return true
			for st_c in cand_stances:
				if not _states_can_coexist(st_c as Dictionary, st_new):
					return true
			cand_stances.append(st_new)
		if (abf & _ABF_HANDLE_EAST) != 0:
			cand_has_handle_east = true
			if has_non_metal_art:
				return true
		elif (abf & _ABF_NON_METAL) != 0:
			cand_has_non_metal = true
			if has_handle_east:
				return true
		if (abf & _ABF_REMNANT) != 0:
			cand_has_remnant = true
			if not has_protect_counter and has_song_art:
				return true
		elif (abf & _ABF_OTHER_SONG) != 0:
			cand_has_other_song = true
			if has_remnant_unprotected:
				return true
		if has_cham_no_bow and (af & _AF_BOW) != 0:
			return true
		if only_mask != 0 and (tm & only_mask) != only_mask:
			return true
		if has_only_raw:
			var tlow: PackedStringArray = bm["tags_lower"]
			for ot_r in only_raw:
				var found_raw: bool = false
				for tg_s in tlow:
					if tg_s == ot_r:
						found_raw = true
						break
				if not found_raw:
					return true
		if not is_adapted:
			var req_vks: PackedStringArray = bm["req_vks"]
			if not req_vks.is_empty():
				if lc == null:
					return true
				for vk in req_vks:
					if lc.purity(vk) < 40.0 - 1e-9:
						return true
		if forbidden_el_mask != 0 and (em & forbidden_el_mask) != 0:
			return true
	if cand_has_remnant and not has_protect_counter and (has_song_art or cand_has_other_song):
		return true
	if cand_has_handle_east and (has_non_metal_art or cand_has_non_metal):
		return true
	if (p_flags & _PF_NEED_HEAL) != 0 and not ctx_has_heal and (cand_af & _AF_HEAL) == 0:
		return true
	if (p_flags & _PF_NEED_CURSE) != 0 and not ctx_has_curse and (cand_af & _AF_CURSE) == 0:
		return true
	if (p_flags & _PF_NEED_STATUS) != 0 and not ctx_has_status and (cand_af & _AF_STATUS) == 0:
		return true
	if (p_flags & _PF_NEED_COMP) != 0 and not ctx_has_companion and (cand_af & _AF_SUMMON) == 0:
		return true
	return false


static func _entry_score(
	e: Dictionary,
	cap_layer: int,
	want_body: bool,
	main_els: Array,
	has_main_els: bool,
	main_tags: int,
	all_tags: int,
	main_el_mask: int,
	owned_el_mask: int,
	main_cidxs: PackedInt32Array,
	cycle_size: int,
	h_gen: float,
	h_neutral: float,
	h_over: float
) -> int:
	var score: int = 0
	var names: PackedStringArray = e["names"]
	if has_main_els and not names.is_empty():
		var matched_names: int = 0
		for el_s in names:
			if main_els.has(el_s):
				score += 20
				matched_names += 1
		if matched_names == names.size():
			score += 12
	var unlocked_cnt: int = 0
	for sab_v in e["score_abs"] as Array:
		var sab: Dictionary = sab_v as Dictionary
		if cap_layer >= int(sab["ul"]):
			unlocked_cnt += 1
			var tm: int = int(sab["tm"])
			var em: int = int(sab["em"])
			if em != 0 and main_el_mask != 0 and (em & main_el_mask) == 0:
				score -= 16 if (owned_el_mask != 0 and (em & owned_el_mask) == 0) else 8
			score += 4 * _popcount32(tm & all_tags)
			if (tm & main_tags) != 0:
				score += 3
	if unlocked_cnt >= 2:
		score += 10
	score += 4 * int(e["tier"])
	var tkind: String = e["tkind"] as String
	if want_body and tkind == "body":
		score += 15
	if tkind == "secret" and has_main_els and not names.is_empty():
		var h: float = h_neutral
		var cand_cidxs: PackedInt32Array = e["harmony_cidxs"]
		if cycle_size > 0 and not cand_cidxs.is_empty() and not main_cidxs.is_empty():
			var worst: float = INF
			for ai in cand_cidxs:
				for mi in main_cidxs:
					var d: int = posmod(ai - mi, cycle_size)
					var pair_h: float = h_neutral
					if d == 1:
						pair_h = h_gen
					elif d == 2 or d == 3:
						pair_h = h_over
					if pair_h < worst:
						worst = pair_h
			h = h_neutral if worst == INF else worst
		if h < 1.0 - 1e-6:
			score -= 25
		elif h > 1.0 + 1e-6:
			score += 8
	return score


## Selects the highest-synergy eligible non-`gen_`/`dia_`, non-forbidden canon template matching
## [param tech_kinds] and `[min_tier, max_tier]`, visiting eligible bucket entries in exact
## original `cong_phap.templates` order with identical scoring, tie-breaking, and RNG consumption.
static func pick(
	gd: GameData,
	meta: Dictionary,
	c: Character,
	tech_kinds: Array,
	max_tier: int,
	layers_per_realm: int,
	aux_ctx: Dictionary,
	rng: RandomNumberGenerator = null,
	want_body: bool = false,
	min_tier: int = 0
) -> String:
	if gd == null or c == null or tech_kinds.is_empty() or min_tier > max_tier:
		return ""
	var idx: Dictionary = _get_index(gd, meta)
	var by_kind_tier: Dictionary = idx["by_kind_tier"] as Dictionary
	var by_kind_tiers: Dictionary = idx["by_kind_tiers"] as Dictionary
	var lc: LinhCan = c.linh_can
	var usable_els := PackedStringArray()
	if lc != null:
		for ek in lc.elements:
			usable_els.append(str(ek))
		for vk in lc.variants:
			var vks: String = str(vk)
			if not lc.elements.has(vks):
				usable_els.append(vks)
	var entries: Array = idx["entries"] as Array
	var single_bucket: Array = []
	var bucket_hits: int = 0
	var cand_idxs: Array[int] = []
	var seen_multi: Dictionary = {}
	var seen_tk: Dictionary = {}
	var want_secret_harmony: bool = false
	for tk_v in tech_kinds:
		var tk: String = str(tk_v)
		if seen_tk.has(tk) or not by_kind_tier.has(tk):
			continue
		seen_tk[tk] = true
		if tk == "secret":
			want_secret_harmony = true
		var tier_map: Dictionary = by_kind_tier[tk] as Dictionary
		for tier in by_kind_tiers[tk] as PackedInt32Array:
			if tier < min_tier or tier > max_tier:
				continue
			var bucket: Dictionary = tier_map[tier] as Dictionary
			var n_arr: Array = bucket["neutral"] as Array
			if not n_arr.is_empty():
				if bucket_hits == 0:
					single_bucket = n_arr
				elif bucket_hits == 1:
					for ei0 in single_bucket:
						var e0: int = int(ei0)
						if bool((entries[e0] as Dictionary)["multi_el"]):
							seen_multi[e0] = true
						cand_idxs.append(e0)
					for ei1 in n_arr:
						cand_idxs.append(int(ei1))
				else:
					for ei1 in n_arr:
						cand_idxs.append(int(ei1))
				bucket_hits += 1
			var by_el: Dictionary = bucket["by_el"] as Dictionary
			if not by_el.is_empty() and not usable_els.is_empty():
				for uel in usable_els:
					if not by_el.has(uel):
						continue
					var e_arr: Array = by_el[uel] as Array
					if e_arr.is_empty():
						continue
					if bucket_hits == 0:
						single_bucket = e_arr
					else:
						if bucket_hits == 1:
							for ei0 in single_bucket:
								var e0: int = int(ei0)
								if bool((entries[e0] as Dictionary)["multi_el"]):
									seen_multi[e0] = true
								cand_idxs.append(e0)
						for ei1 in e_arr:
							var e1: int = int(ei1)
							if bool((entries[e1] as Dictionary)["multi_el"]):
								if seen_multi.has(e1):
									continue
								seen_multi[e1] = true
							cand_idxs.append(e1)
					bucket_hits += 1
	if bucket_hits == 0:
		return ""
	var ordered: Array = single_bucket
	if bucket_hits > 1:
		cand_idxs.sort()
		ordered = cand_idxs
	var c_techs: Dictionary = c.techniques
	var layer_base: int = layers_per_realm * (c.realm_index + 1)
	var existing_art_ids: Dictionary = aux_ctx["existing_art_ids"] as Dictionary
	var existing_stances: Array = aux_ctx["existing_stances"] as Array
	var has_handle_east: bool = bool(aux_ctx["has_handle_east"])
	var has_non_metal_art: bool = bool(aux_ctx["has_non_metal_art"])
	var has_remnant_unprotected: bool = bool(aux_ctx["has_remnant_unprotected"])
	var has_protect_counter: bool = bool(aux_ctx["has_protect_counter"])
	var has_song_art: bool = bool(aux_ctx["has_song_art"])
	var forbid_block: bool = bool(aux_ctx.get("forbid_block", false))
	var has_cham_no_bow: bool = bool(aux_ctx.get("has_cham_no_bow", false))
	var forbidden_el_mask: int = int(aux_ctx.get("forbidden_el_mask", 0))
	var ctx_has_heal: bool = bool(aux_ctx.get("has_heal", false))
	var ctx_has_curse: bool = bool(aux_ctx.get("has_curse", false))
	var ctx_has_status: bool = bool(aux_ctx.get("has_status", false))
	var ctx_has_companion: bool = bool(aux_ctx.get("has_companion", false))
	var only_tags: Array = aux_ctx["only_tags"] as Array
	var only_mask: int = 0
	var only_raw := PackedStringArray()
	if not only_tags.is_empty():
		var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
		for ot_v in only_tags:
			var ot: String = str(ot_v)
			var ot_bit: int = int(tag_bits.get(ot, 0))
			if ot_bit != 0:
				only_mask |= ot_bit
			else:
				only_raw.append(ot)
	var main_els: Array = aux_ctx["main_elements"] as Array
	var has_main_els: bool = not main_els.is_empty()
	var main_tags: int = int(aux_ctx.get("main_tags_mask", 0))
	var all_tags: int = int(aux_ctx.get("all_tags_mask", main_tags))
	var main_el_mask: int = int(aux_ctx.get("main_el_mask", 0))
	var owned_el_mask: int = int(aux_ctx.get("owned_el_mask", 0))
	var cycle_size: int = int(idx["cycle_size"])
	var h_gen: float = float(idx["h_gen"])
	var h_neutral: float = float(idx["h_neutral"])
	var h_over: float = float(idx["h_over"])
	var main_cidxs := PackedInt32Array()
	if want_secret_harmony and has_main_els and cycle_size > 0:
		var cycle_idx: Dictionary = idx["cycle_idx"] as Dictionary
		var el_to_cidxs: Dictionary = idx["el_to_cidxs"] as Dictionary
		for mel_v in main_els:
			for hci in _harmony_cidxs_for(gd, cycle_idx, el_to_cidxs, str(mel_v)):
				if not main_cidxs.has(hci):
					main_cidxs.append(hci)
	var best_score: int = -999999
	var best_ids: Array = []
	for ei_v in ordered:
		var e: Dictionary = entries[int(ei_v)] as Dictionary
		var tid: String = e["id"] as String
		var block_tid: String = e["block_tid"] as String
		if c_techs.has(tid) or block_tid == "" or c_techs.has(block_tid):
			continue
		var cap_layer: int = clampi(layer_base, 1, int(e["layers"]))
		if cap_layer < int(e["min_ul"]):
			continue
		if _entry_blocked(
			e, lc, cap_layer, existing_art_ids, existing_stances,
			has_handle_east, has_non_metal_art, has_remnant_unprotected, has_protect_counter,
			has_song_art, forbid_block, has_cham_no_bow, only_mask, only_raw, forbidden_el_mask,
			ctx_has_heal, ctx_has_curse, ctx_has_status, ctx_has_companion
		):
			continue
		var sc: int = _entry_score(
			e, cap_layer, want_body, main_els, has_main_els,
			main_tags, all_tags, main_el_mask, owned_el_mask,
			main_cidxs, cycle_size, h_gen, h_neutral, h_over
		)
		if sc > best_score:
			best_score = sc
			best_ids = [tid]
		elif sc == best_score:
			best_ids.append(tid)
	if best_ids.is_empty():
		return ""
	best_ids.sort()
	return str(RngUtils.pick(rng, best_ids)) if (rng != null and best_ids.size() > 1) else str(best_ids[0])
