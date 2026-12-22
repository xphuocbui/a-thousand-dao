extends RefCounted
## Builds static control-stat, slot-safety, talent-stat, Cluster Mastery, trait, and Công Pháp
## metadata consumed by native `WorldSimCore` auction kernels (`_auction_gd_meta`).

const _CTRL_STAT_CODES := {
	"than_hon": 0,
	"than_thuc_pct": 1,
	"artifact_slots": 2,
	"single_artifact": 3,
}
const _TALENT_STAT_CODES := {
	"ngo_tinh": 4,
	"can_cot": 5,
}
const _CTRL_AND_TALENT_CODES := {
	"than_hon": 0,
	"than_thuc_pct": 1,
	"artifact_slots": 2,
	"single_artifact": 3,
	"ngo_tinh": 4,
	"can_cot": 5,
}
const _SLOT_STAT_KEYS := {
	"bonus_slots": true,
	"artifact_slots": true,
	"single_artifact": true,
}


static func _as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _as_arr(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _row_scope_empty(d: Dictionary) -> bool:
	var sc: Variant = d.get("scope", null)
	return sc == null or (sc is Array and (sc as Array).is_empty())


static func _is_not_run(v: Variant) -> bool:
	if v is bool:
		return v as bool
	if v is String:
		return not (v as String).is_empty()
	if v is int or v is float:
		return float(v) != 0.0
	return false


static func _dict_touches_keys(v: Variant, keys: Dictionary) -> bool:
	if v == null:
		return false
	var js: String = JSON.stringify(v)
	for k in keys:
		if js.contains(str(k)):
			return true
	return false


static func _accum_plain_rows(
	rows_v: Variant, key_field: String, out: PackedFloat64Array, codes: Dictionary
) -> PackedFloat64Array:
	for r_v in _as_arr(rows_v):
		if not (r_v is Dictionary) or not _row_scope_empty(r_v as Dictionary):
			continue
		var rd: Dictionary = r_v as Dictionary
		var code: int = int(codes.get(str(rd.get(key_field, "")), -1))
		if code >= 0:
			var val: float = float(rd.get("value", 0.0))
			if val != 0.0:
				out[code] += val
	return out


static func _parse_cluster_id(cl_v: Variant) -> int:
	if cl_v is int:
		return int(cl_v) if int(cl_v) >= 0 else -1
	if cl_v is float and DataRegistry.is_json_int(cl_v):
		var iv: int = int(cl_v)
		return iv if iv >= 0 else -1
	return -1


static func _build_cong_phap_meta(el_d: Dictionary, cp_src: Variant) -> Dictionary:
	var cp_f: Dictionary = _as_dict(cp_src)
	var harm: Dictionary = _as_dict(cp_f.get("harmony", null))
	var cp_cycle: Array = _as_arr(el_d.get("cycle", null))
	var cp_cycle_len: int = cp_cycle.size()
	var cp_harmony_idx: Dictionary = {}
	var els_d: Dictionary = _as_dict(el_d.get("elements", null))
	for ek in els_d:
		var es: String = str(ek)
		var eidx: int = cp_cycle.find(es)
		var arr := PackedInt32Array()
		if eidx >= 0:
			arr.append(eidx)
		cp_harmony_idx[es] = arr
	for v_raw in _as_arr(el_d.get("variants", null)):
		if v_raw is Dictionary:
			var vd: Dictionary = v_raw as Dictionary
			var vid: String = str(vd.get("id", ""))
			if vid != "" and not cp_harmony_idx.has(vid):
				var v_arr := PackedInt32Array()
				for r_v in _as_arr(vd.get("requires", null)):
					var ridx: int = cp_cycle.find(str(r_v))
					if ridx >= 0:
						v_arr.append(ridx)
				cp_harmony_idx[vid] = v_arr
	var cp_div: float = float(cp_f.get("strength_comp_divisor", 100.0))
	return {
		"has_tech_ctrl_cfg": (not cp_f.is_empty()) and cp_div != 0.0,
		"cp_strength_comp_mean": float(cp_f.get("strength_comp_mean", 50.0)),
		"cp_strength_comp_divisor": cp_div,
		"cp_strength_comp_body_share": float(cp_f.get("strength_comp_body_share", 0.5)),
		"cp_bonus_layer_floor": float(cp_f.get("bonus_layer_floor", 0.5)),
		"cp_body_factor_cap": float(cp_f.get("body_factor_cap", 2.0)),
		"cp_harmony_neutral": float(harm.get("neutral", 1.0)),
		"cp_harmony_gen": float(harm.get("main_generates", 1.0)),
		"cp_harmony_over": float(harm.get("overcoming", 1.0)),
		"cp_cycle_len": cp_cycle_len,
		"cp_harmony_idx": cp_harmony_idx,
	}


## Builds Wave 9/10 control-stat, slot-safety, talent-stat, mastery (`mastery_ctrl_ids`,
## `mastery_ctrl_mods`, `mastery_talent_ids`, `mastery_amp_pct`, `tree_node_cluster`),
## 6-element `trait_ctrl_mods`, and `cp_*` metadata from the caller's exact file snapshots.
static func build(gd: GameData, srcs: Dictionary, has_realm_tt_mult: bool) -> Dictionary:
	var el_d: Dictionary = _as_dict(srcs.get("el_src", null))
	var fx_lib: Dictionary = _as_dict(_as_dict(srcs.get("fx_src", null)).get("effects", null))
	var slot_effects: Dictionary = {}
	var ctrl_effects: Dictionary = {}
	var talent_effects: Dictionary = {}
	for ek_fx in fx_lib:
		var ed: Dictionary = _as_dict(fx_lib[ek_fx])
		if ed.is_empty() or _is_not_run(ed.get("not_run", false)):
			continue
		var ekey: String = str(ek_fx)
		for ln_v in _as_arr(ed.get("lines", null)):
			if ln_v is Dictionary:
				var ld: Dictionary = ln_v as Dictionary
				var lk: String = str(ld.get("key", ""))
				if _SLOT_STAT_KEYS.has(lk):
					slot_effects[ekey] = true
				if _row_scope_empty(ld):
					if _CTRL_STAT_CODES.has(lk):
						ctrl_effects[ekey] = true
					if _TALENT_STAT_CODES.has(lk):
						talent_effects[ekey] = true
		for sfe_v in _as_arr(ed.get("sheet_from", null)):
			if sfe_v is Dictionary:
				var sfk: String = str((sfe_v as Dictionary).get("key", ""))
				if _SLOT_STAT_KEYS.has(sfk):
					slot_effects[ekey] = true
				if _CTRL_STAT_CODES.has(sfk):
					ctrl_effects[ekey] = true
				if _TALENT_STAT_CODES.has(sfk):
					talent_effects[ekey] = true

	var tree_slot_nodes: Dictionary = {}
	var tree_effect_nodes: Dictionary = {}
	var tree_ctrl_nodes: Dictionary = {}
	var tree_ctrl_effect_nodes: Dictionary = {}
	var tree_talent_nodes: Dictionary = {}
	var tree_talent_effect_nodes: Dictionary = {}
	var tree_node_cluster: Dictionary = {}
	for n_v in _as_arr(_as_dict(srcs.get("dd_map_src", null)).get("nodes", null)):
		if not (n_v is Dictionary):
			continue
		var nd_t: Dictionary = n_v as Dictionary
		var tid: int = int(nd_t.get("id", -1))
		var eff_v: Variant = nd_t.get("effect", "")
		var eff_s: String = eff_v as String if eff_v is String else ""
		if eff_s != "":
			tree_effect_nodes[tid] = eff_s
			var ef_short: String = eff_s.split(" (")[0] if eff_s.contains(" (") else eff_s
			if slot_effects.has(ef_short):
				tree_slot_nodes[tid] = true
			if ctrl_effects.has(ef_short):
				tree_ctrl_effect_nodes[tid] = true
			if talent_effects.has(ef_short):
				tree_talent_effect_nodes[tid] = true
		var mods_a: Array = _as_arr(nd_t.get("mods", null))
		if mods_a.is_empty():
			continue
		var area_v: Variant = nd_t.get("area", "exact")
		var parts: PackedStringArray = (area_v as String if area_v is String else "exact").split(":")
		var ak: int = 1 if parts[0] == "el" else (2 if parts[0] == "var" else (3 if parts[0] == "border" else (4 if parts[0] == "chaos" else 0)))
		var p1: String = parts[1] if parts.size() >= 2 else ""
		var p2: String = parts[2] if parts.size() >= 3 else ""
		var ctrl_entry: Array = [ak, p1, p2]
		var tal_entry: Array = [ak, p1, p2]
		for m_v in mods_a:
			if not (m_v is Dictionary) or not _row_scope_empty(m_v as Dictionary):
				continue
			var md: Dictionary = m_v as Dictionary
			var st_m: String = str(md.get("stat", ""))
			if _SLOT_STAT_KEYS.has(st_m):
				tree_slot_nodes[tid] = true
			var code_c: int = int(_CTRL_STAT_CODES.get(st_m, -1))
			if code_c >= 0:
				ctrl_entry.append(code_c)
				ctrl_entry.append(float(md.get("value", 0.0)))
			else:
				var code_t: int = int(_TALENT_STAT_CODES.get(st_m, -1))
				if code_t >= 0:
					tal_entry.append(code_t)
					tal_entry.append(float(md.get("value", 0.0)))
		var has_ctrl_e: bool = ctrl_entry.size() >= 5
		var has_tal_e: bool = tal_entry.size() >= 5
		if has_ctrl_e:
			tree_ctrl_nodes[tid] = ctrl_entry
		if has_tal_e:
			tree_talent_nodes[tid] = tal_entry
		if has_ctrl_e or has_tal_e:
			var cid: int = _parse_cluster_id(nd_t.get("cluster", null))
			if cid >= 0:
				tree_node_cluster[tid] = cid

	var trait_slot_ids: Dictionary = {}
	var trait_ctrl_mods: Dictionary = {}
	var tr_d: Dictionary = _as_dict(srcs.get("tr_src", null))
	for tk_kind in NpcTraits.ALL_KINDS:
		var is_tal: bool = tk_kind == "talent"
		for tr_v in _as_arr(tr_d.get(tk_kind, null)):
			if not (tr_v is Dictionary):
				continue
			var tr_rec: Dictionary = tr_v as Dictionary
			var tr_id: String = str(tr_rec.get("id", ""))
			if tr_id == "":
				continue
			if _dict_touches_keys(tr_rec, _SLOT_STAT_KEYS):
				trait_slot_ids[tr_id] = true
			if is_tal:
				var t_vecs: Array = []
				var any_tal_ctrl: bool = false
				for td_v in _as_arr(tr_rec.get("tiers", null)):
					var tvec := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
					var td_t: Dictionary = _as_dict(td_v)
					var tal_adds: Dictionary = _as_dict(td_t.get("talent", null))
					for sk_t in tal_adds:
						var sc_t: int = int(_CTRL_AND_TALENT_CODES.get(str(sk_t), -1))
						if sc_t >= 0:
							var tv_f: float = float(tal_adds[sk_t])
							if tv_f != 0.0:
								tvec[sc_t] += tv_f
								any_tal_ctrl = true
					tvec = _accum_plain_rows(td_t.get("rows", null), "stat", tvec, _CTRL_AND_TALENT_CODES)
					if not any_tal_ctrl:
						for tv_c in tvec:
							if tv_c != 0.0:
								any_tal_ctrl = true
								break
					t_vecs.append(tvec)
				if any_tal_ctrl and not t_vecs.is_empty():
					trait_ctrl_mods["talent:%s:0" % tr_id] = t_vecs[0]
					trait_ctrl_mods["talent:%s" % tr_id] = t_vecs[t_vecs.size() - 1]
					for ti_t in t_vecs.size():
						trait_ctrl_mods["talent:%s:%d" % [tr_id, ti_t + 1]] = t_vecs[ti_t]
			else:
				var pvec := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
				for gk in ["boon", "cost", "rows"]:
					pvec = _accum_plain_rows(tr_rec.get(gk, null), "stat", pvec, _CTRL_AND_TALENT_CODES)
				var hit_p: bool = false
				for pv_c in pvec:
					if pv_c != 0.0:
						hit_p = true
						break
				if hit_p:
					trait_ctrl_mods[tr_id] = pvec

	var variants_raw: Variant = el_d.get("variants", null)
	var any_variant_slot: bool = _dict_touches_keys(variants_raw, _SLOT_STAT_KEYS)
	var any_variant_ctrl: bool = _dict_touches_keys(variants_raw, _CTRL_STAT_CODES)
	var any_variant_talent: bool = _dict_touches_keys(variants_raw, _TALENT_STAT_CODES)
	var ve_d: Dictionary = _as_dict(el_d.get("variant_effects", null))
	for vk_e in ve_d:
		for vl_v in _as_arr(ve_d[vk_e]):
			if vl_v is Dictionary:
				var vs_e: String = str((vl_v as Dictionary).get("stat", ""))
				if _SLOT_STAT_KEYS.has(vs_e):
					any_variant_slot = true
				if _CTRL_STAT_CODES.has(vs_e):
					any_variant_ctrl = true
				if _TALENT_STAT_CODES.has(vs_e):
					any_variant_talent = true

	var ce_d: Dictionary = _as_dict(srcs.get("ce_src", null))
	var perks_raw: Variant = ce_d.get("perks", null)
	var player_raw: Variant = ce_d.get("player", null)
	var prot_raw: Variant = ce_d.get("protagonist", null)
	var any_perk_slot: bool = _dict_touches_keys(perks_raw, _SLOT_STAT_KEYS)
	var any_perk_ctrl: bool = _dict_touches_keys(perks_raw, _CTRL_STAT_CODES)
	var any_perk_talent: bool = _dict_touches_keys(perks_raw, _TALENT_STAT_CODES)
	var any_edge_slot: bool = _dict_touches_keys(player_raw, _SLOT_STAT_KEYS) or _dict_touches_keys(prot_raw, _SLOT_STAT_KEYS)
	var any_edge_ctrl: bool = _dict_touches_keys(player_raw, _CTRL_STAT_CODES) or _dict_touches_keys(prot_raw, _CTRL_STAT_CODES)
	var any_edge_talent: bool = _dict_touches_keys(player_raw, _TALENT_STAT_CODES) or _dict_touches_keys(prot_raw, _TALENT_STAT_CODES)

	var sets_d: Dictionary = _as_dict(srcs.get("sets_src", null))
	var set_min_default: int = maxi(2, int(_as_dict(sets_d.get("constants", null)).get("set_bonus_min_pieces", 2)))
	var any_set_slot: bool = false
	var any_set_ctrl: bool = false
	var ctrl_set_ids: Dictionary = {}
	for s_v in _as_arr(sets_d.get("sets", null)):
		var sd_s: Dictionary = _as_dict(s_v)
		var set_id_s: String = str(sd_s.get("id", ""))
		for b_v in _as_arr(sd_s.get("bonuses", null)):
			var bd_s: Dictionary = _as_dict(b_v)
			var req_pieces: int = maxi(set_min_default, int(bd_s.get("pieces", set_min_default)))
			for lm_v in _as_arr(bd_s.get("modifiers", null)):
				if lm_v is Dictionary and _row_scope_empty(lm_v as Dictionary):
					var lk_s: String = str((lm_v as Dictionary).get("key", ""))
					if _SLOT_STAT_KEYS.has(lk_s):
						any_set_slot = true
					if _CTRL_STAT_CODES.has(lk_s):
						any_set_ctrl = true
						if set_id_s != "":
							ctrl_set_ids[set_id_s] = mini(int(ctrl_set_ids.get(set_id_s, req_pieces)), req_pieces)

	var forms_raw: Variant = _as_dict(srcs.get("form_src", null)).get("formations", null)
	var any_formation_slot: bool = _dict_touches_keys(forms_raw, _SLOT_STAT_KEYS)
	var any_formation_ctrl: bool = _dict_touches_keys(forms_raw, _CTRL_STAT_CODES)
	var any_formation_talent: bool = _dict_touches_keys(forms_raw, _TALENT_STAT_CODES)

	var any_hall_slot: bool = false
	var any_hall_ctrl: bool = false
	var pb_kinds: Dictionary = _as_dict(_as_dict(srcs.get("pb_src", null)).get("kinds", null))
	for hk in pb_kinds:
		var kd_h: Dictionary = _as_dict(pb_kinds[hk])
		for hf in ["member_stats", "seat_stats"]:
			for sk_h in _as_dict(kd_h.get(hf, null)):
				var sk_s: String = str(sk_h)
				if _SLOT_STAT_KEYS.has(sk_s):
					any_hall_slot = true
				if _CTRL_STAT_CODES.has(sk_s):
					any_hall_ctrl = true

	var any_mastery_ctrl: bool = false
	var mastery_ctrl_ids: Dictionary = {}
	var mastery_ctrl_mods: Dictionary = {}
	var mastery_talent_ids: Dictionary = {}
	var mastery_amp_pct: Dictionary = {}
	var has_dd_map: bool = srcs.get("dd_map_src", null) != null
	var dm_groups: Dictionary = _as_dict(_as_dict(srcs.get("dm_src", null)).get("groups", null))
	for gk_m in dm_groups:
		for opt_v in _as_arr(_as_dict(dm_groups[gk_m]).get("options", null)):
			if not (opt_v is Dictionary):
				continue
			var od_m: Dictionary = opt_v as Dictionary
			var mid: String = str(od_m.get("id", "")).strip_edges()
			var ef_v: Variant = od_m.get("effect", "")
			var ef_m: String = ef_v as String if ef_v is String else ""
			var ef_short_m: String = ef_m.split(" (")[0] if ef_m.contains(" (") else ef_m
			var has_ctrl_eff: bool = ef_short_m != "" and ctrl_effects.has(ef_short_m)
			var has_tal_eff: bool = ef_short_m != "" and talent_effects.has(ef_short_m)
			var mvec := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
			var hit_ctrl: bool = false
			var hit_tal: bool = false
			for om_r in _as_arr(od_m.get("mods", null)):
				if not (om_r is Dictionary) or not _row_scope_empty(om_r as Dictionary):
					continue
				var om_d: Dictionary = om_r as Dictionary
				var om_st: String = str(om_d.get("stat", ""))
				var om_val: float = float(om_d.get("value", 0.0))
				var code_mc: int = int(_CTRL_STAT_CODES.get(om_st, -1))
				if code_mc >= 0:
					if om_val != 0.0:
						mvec[code_mc] += om_val
						hit_ctrl = true
				else:
					var code_mt: int = int(_TALENT_STAT_CODES.get(om_st, -1))
					if code_mt >= 0 and om_val != 0.0:
						mvec[code_mt] += om_val
						hit_tal = true
			if hit_ctrl or has_ctrl_eff:
				any_mastery_ctrl = true
				if mid != "":
					mastery_ctrl_ids[mid] = true
			if (hit_tal or has_tal_eff) and mid != "":
				mastery_talent_ids[mid] = true
			if has_dd_map and (hit_ctrl or hit_tal) and not has_ctrl_eff and not has_tal_eff and mid != "":
				mastery_ctrl_mods[mid] = mvec
			var amp_v: float = float(od_m.get("cluster_amp_pct", 0.0))
			if amp_v != 0.0 and mid != "":
				mastery_amp_pct[mid] = amp_v

	var dao_raw: Variant = srcs.get("dao_src", null)
	var any_way_ctrl: bool = _dict_touches_keys(dao_raw, _CTRL_STAT_CODES)
	var any_way_talent: bool = _dict_touches_keys(dao_raw, _TALENT_STAT_CODES)
	# Guard against world_sim_core.cpp checking npc_traits.keys() instead of NpcTraits.held(npc) if ever populated.
	var slot_safe_ok: bool = trait_slot_ids.is_empty()
	var cp_meta: Dictionary = _build_cong_phap_meta(el_d, srcs.get("cp_src", null))
	var out := {
		"tree_slot_nodes": tree_slot_nodes,
		"tree_effect_nodes": tree_effect_nodes,
		"tree_ctrl_nodes": tree_ctrl_nodes,
		"tree_ctrl_effect_nodes": tree_ctrl_effect_nodes,
		"tree_talent_nodes": tree_talent_nodes,
		"tree_talent_effect_nodes": tree_talent_effect_nodes,
		"tree_node_cluster": tree_node_cluster,
		"effects_loaded": true,
		"trait_slot_ids": trait_slot_ids,
		"trait_ctrl_mods": trait_ctrl_mods,
		"any_variant_slot": any_variant_slot,
		"any_perk_slot": any_perk_slot,
		"any_edge_slot": any_edge_slot,
		"any_set_slot": any_set_slot,
		"any_formation_slot": any_formation_slot,
		"any_hall_slot": any_hall_slot,
		"any_variant_ctrl": any_variant_ctrl,
		"any_perk_ctrl": any_perk_ctrl,
		"any_edge_ctrl": any_edge_ctrl,
		"any_set_ctrl": any_set_ctrl,
		"ctrl_set_ids": ctrl_set_ids,
		"any_formation_ctrl": any_formation_ctrl,
		"any_hall_ctrl": any_hall_ctrl,
		"any_mastery_ctrl": any_mastery_ctrl,
		"any_way_ctrl": any_way_ctrl,
		"any_variant_talent": any_variant_talent,
		"any_perk_talent": any_perk_talent,
		"any_edge_talent": any_edge_talent,
		"any_formation_talent": any_formation_talent,
		"any_way_talent": any_way_talent,
		"mastery_ctrl_ids": mastery_ctrl_ids,
		"mastery_ctrl_mods": mastery_ctrl_mods,
		"mastery_talent_ids": mastery_talent_ids,
		"mastery_amp_pct": mastery_amp_pct,
		"has_slot_safety_meta": slot_safe_ok,
		"has_exact_extra_cfg": slot_safe_ok and has_realm_tt_mult,
		"unit_ngo_tinh": 1.0 / gd.stat_precision("ngo_tinh"),
		"unit_can_cot": 1.0 / gd.stat_precision("can_cot"),
	}
	out.merge(cp_meta)
	return out
