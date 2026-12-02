class_name NpcTraits
extends RefCounted

## NPC Traits (design/gdd/npc-traits.md, catalogue design/gdd/npc-traits-catalogue.md; data assets/data/traits.json):
## every person holds traits across ten kinds — v1 (3 personality traits with no opposed pair, 1 calling, 0-2 kept
## fate-given, 0-2 gained) and v2 (1 upbringing, 0-2 talent families at tier 1-3 [1-3 for authored tier A], 0-2 path,
## 0-1 lifestyle, 0-2 health, 0-1 coping). The record is [code]npc_traits[/code] on the person:
## {personality: [ids], calling: id, fate: [ids], gained: [{id, expires, target}], upbringing: id,
## talent: [{id, tier}], path: [ids], lifestyle: id, health: [ids], coping: {} | {id, expires?, refreshes, hardened}}.
## Everything else — stat rows (F1/F1b), choice weights (F2/F7), opinion with likes (F3), Sects F15 pulls + policy
## hooks, and opened hooks / dialogue verbs (rule 8a) — is derived from the catalogue when read.

const FILE := "traits"
const KINDS_V1 := ["personality", "callings", "fate", "gained"]
const KINDS_V2 := ["upbringing", "talent", "path", "lifestyle", "health", "coping"]
const ALL_KINDS := ["personality", "callings", "fate", "gained", "upbringing", "talent", "path", "lifestyle", "health", "coping"]
## Tie-break order for resolving One-element devotee's [code]own_top_element[/code] scope (rule 7, AC-NT-54).
const BASE_ELEMENT_ORDER := ["kim", "moc", "thuy", "hoa", "tho"]
const KIND_LABELS := {
	"personality": "Tính tình",
	"callings": "Nghề nghiệp",
	"fate": "Bẩm sinh",
	"gained": "Hậu thiên",
	"upbringing": "Xuất thân",
	"talent": "Thiên phú",
	"path": "Tu hành",
	"lifestyle": "Thú vui",
	"health": "Thương bệnh",
	"coping": "Ứng phó",
}
const _ENV_SCOPES := [
	"ground", "terrain", "biome", "weather", "place", "time", "season",
	"forest", "mountain", "river", "sea", "city", "village", "wild",
	"day", "night", "spring", "summer", "autumn", "winter", "rain", "snow", "cold_months",
	"own_abode", "vein", "inside_array",
]
const _HOOK_PREFIXES := ["event:", "verb:", "policy:", "stance:", "craft:"]

static var _cache: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()
static var _last_gd_id: int = 0
static var _last_cat: Dictionary = {}
static var _last_frozen: bool = false
static var _hash_ready: bool = false
static var _h_traits_pfx: int = 0
static var _h_traits_v2_pfx: int = 0
static var _b_upbringing := PackedByteArray()
static var _b_talent := PackedByteArray()
static var _b_path := PackedByteArray()
static var _b_health := PackedByteArray()
static var _b_lifestyle := PackedByteArray()
static var _b_coping := PackedByteArray()


static func _ensure_hash_constants() -> void:
	if _hash_ready:
		return
	_h_traits_pfx = RngUtils.stable_hash("traits:")
	_h_traits_v2_pfx = RngUtils.stable_hash("traits_v2:")
	_b_upbringing = ":upbringing".to_utf8_buffer()
	_b_talent = ":talent".to_utf8_buffer()
	_b_path = ":path".to_utf8_buffer()
	_b_health = ":health".to_utf8_buffer()
	_b_lifestyle = ":lifestyle".to_utf8_buffer()
	_b_coping = ":coping".to_utf8_buffer()
	_hash_ready = true


static func _build_calling_entry(base_cw: Dictionary, sect_cw: Dictionary, add_sect: bool) -> Dictionary:
	var cw: Dictionary = base_cw.duplicate()
	if add_sect:
		for c in sect_cw:
			cw[c] = float(cw.get(c, 0.0)) + float(sect_cw[c])
	if cw.is_empty():
		return {"ids": PackedStringArray(), "weights": PackedFloat64Array(), "total": 0.0, "last_pos": -1, "valid": false}
	var keys: Array = cw.keys()
	keys.sort()
	var n: int = keys.size()
	var ids := PackedStringArray()
	var weights := PackedFloat64Array()
	ids.resize(n)
	weights.resize(n)
	var total: float = 0.0
	var last_pos: int = -1
	var valid: bool = true
	for i in n:
		var ck: Variant = keys[i]
		ids[i] = str(ck)
		var raw: float = float(cw[ck])
		if not is_finite(raw):
			valid = false
			weights[i] = 0.0
			continue
		var w: float = maxf(raw, 0.0)
		weights[i] = w
		total += w
		if w > 0.0:
			last_pos = i
	if total <= 0.0 or not is_finite(total) or last_pos < 0:
		valid = false
	return {"ids": ids, "weights": weights, "total": total, "last_pos": last_pos, "valid": valid}


## The catalogue indexed across all ten kinds: {by_id, kind, by_name, retired_fates, opposed_map, policy_hooks,
## verb_hooks, verb_side, file}, plus pre-cached roll tables keyed safely by `is_same(instance_from_id(id), gd)`.
static func catalogue(gd: GameData) -> Dictionary:
	var key: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cache_mutex.lock()
	if key == _last_gd_id and is_instance_id_valid(key) and is_same(instance_from_id(key), gd) and not _last_cat.is_empty():
		if _last_frozen and is_frz:
			var fast_frz: Dictionary = _last_cat
			_cache_mutex.unlock()
			return fast_frz
		var f_chk: Dictionary = gd.file(FILE)
		if is_same(_last_cat.file, f_chk):
			_last_frozen = is_frz
			var fast_cat: Dictionary = _last_cat
			_cache_mutex.unlock()
			return fast_cat
	var f: Dictionary = gd.file(FILE)
	var hit: Variant = _cache.get(key, null)
	if hit is Dictionary and is_instance_id_valid(key) and is_same(instance_from_id(key), gd) and is_same((hit as Dictionary).file, f):
		_last_gd_id = key
		_last_cat = hit as Dictionary
		_last_frozen = is_frz
		var hit_cat: Dictionary = _last_cat
		_cache_mutex.unlock()
		return hit_cat
	_cache_mutex.unlock()
	var by_id := {}
	var kind := {}
	var by_name := {}
	for k in ALL_KINDS:
		for t in f.get(k, []):
			var tid: String = str(t.id)
			by_id[tid] = t
			kind[tid] = k
			by_name[tid.to_lower()] = tid
			var nm: String = str(t.get("name", "")).to_lower()
			if nm != "":
				by_name[nm] = tid
	# Register talent tier display names (after primary names so primary ids/names take precedence).
	for t in f.get("talent", []):
		var tid: String = str(t.id)
		for tn in Array(t.get("tier_names", [])) + Array(t.get("tier_names_vi", [])):
			var low: String = str(tn).strip_edges().to_lower()
			if low != "" and not by_name.has(low):
				by_name[low] = tid
	var retired_fates := {}
	var raw_retired: Dictionary = f.get("retired_fates", {})
	for slug in raw_retired:
		var conv: Dictionary = raw_retired[slug]
		var low: String = str(slug).strip_edges().to_lower()
		retired_fates[low] = conv
		retired_fates[low.replace("_", "-")] = conv
		retired_fates[low.replace("_", " ")] = conv
	var opposed_map := {}
	var opposed_set := {}
	for pair in f.get("opposed_v2", []):
		if pair is Array and pair.size() >= 2:
			var a: String = str(pair[0])
			var b: String = str(pair[1])
			if not opposed_map.has(a):
				opposed_map[a] = []
				opposed_set[a] = {}
			if not (opposed_map[a] as Array).has(b):
				(opposed_map[a] as Array).append(b)
				(opposed_set[a] as Dictionary)[b] = true
			if not opposed_map.has(b):
				opposed_map[b] = []
				opposed_set[b] = {}
			if not (opposed_map[b] as Array).has(a):
				(opposed_map[b] as Array).append(a)
				(opposed_set[b] as Dictionary)[a] = true
	var verb_hooks: Array = Array(f.get("verb_hooks", []))
	var verb_side := {}
	for vh in verb_hooks:
		if vh is Dictionary and str(vh.get("id", "")) != "":
			verb_side[str(vh.id)] = str(vh.get("side", "self"))
	var slot_stats := {"artifact_slots": true, "single_artifact": true, "than_thuc_pct": true, "than_thuc": true, "than_hon": true}
	var slot_traits := {}
	var has_neg_art_slots: bool = false
	for tid_k in by_id:
		var t_rec: Dictionary = by_id[tid_k]
		var touches: bool = false
		var top_st: String = str(t_rec.get("stat", ""))
		if slot_stats.has(top_st):
			touches = true
			if top_st == "artifact_slots" and float(t_rec.get("value", 0.0)) < 0.0:
				has_neg_art_slots = true
		for group_key in ["boon", "cost", "rows"]:
			var gv: Variant = t_rec.get(group_key)
			if gv is Array:
				for row in gv as Array:
					if row is Dictionary:
						var rst: String = str((row as Dictionary).get("stat", ""))
						if slot_stats.has(rst):
							touches = true
							if rst == "artifact_slots" and float((row as Dictionary).get("value", 0.0)) < 0.0:
								has_neg_art_slots = true
		var tv: Variant = t_rec.get("tiers")
		if tv is Array:
			for tier in tv as Array:
				if tier is Dictionary:
					var trv: Variant = (tier as Dictionary).get("rows")
					if trv is Array:
						for row in trv as Array:
							if row is Dictionary:
								var rst2: String = str((row as Dictionary).get("stat", ""))
								if slot_stats.has(rst2):
									touches = true
									if rst2 == "artifact_slots" and float((row as Dictionary).get("value", 0.0)) < 0.0:
										has_neg_art_slots = true
		if touches:
			slot_traits[tid_k] = true

	# Pre-cached flat numeric stat LUTs (zero string formatting or row dict churn in add_mods_numeric()).
	var plain_lut := {}
	var scoped_lut := {}
	var talent_lut := {}
	for tid_k in by_id:
		var t_rec: Dictionary = by_id[tid_k]
		var tk: String = str(kind.get(tid_k, ""))
		if tk == "talent":
			var tiers_raw: Array = Array(t_rec.get("tiers", []))
			if not tiers_raw.is_empty():
				var tiers_lut: Array = []
				tiers_lut.resize(tiers_raw.size())
				for ti in tiers_raw.size():
					var td: Dictionary = tiers_raw[ti] as Dictionary
					var p_stats := PackedStringArray()
					var p_vals := PackedFloat64Array()
					var s_rows: Array = []
					var t_adds_v: Variant = td.get("talent")
					if t_adds_v is Dictionary:
						for stat_k in (t_adds_v as Dictionary):
							p_stats.append(str(stat_k))
							p_vals.append(float((t_adds_v as Dictionary)[stat_k]))
					var tr_v: Variant = td.get("rows")
					if tr_v is Array:
						for r_raw in tr_v as Array:
							var r_d: Dictionary = r_raw as Dictionary
							var r_sc_v: Variant = r_d.get("scope")
							if r_sc_v is Array and not (r_sc_v as Array).is_empty():
								var sc_strs: Array = []
								var has_top: bool = false
								for sc_el in r_sc_v as Array:
									var ss: String = str(sc_el)
									if ss == "own_top_element":
										has_top = true
									sc_strs.append(ss)
								s_rows.append([str(r_d.stat), float(r_d.value), sc_strs, has_top])
							else:
								p_stats.append(str(r_d.stat))
								p_vals.append(float(r_d.value))
					tiers_lut[ti] = [p_stats, p_vals, s_rows]
				talent_lut[tid_k] = tiers_lut
		else:
			var p_stats := PackedStringArray()
			var p_vals := PackedFloat64Array()
			var s_rows: Array = []
			for group_key in ["boon", "cost", "rows"]:
				var gv: Variant = t_rec.get(group_key)
				if gv is Array:
					for r_raw in gv as Array:
						var r_d: Dictionary = r_raw as Dictionary
						var r_sc_v: Variant = r_d.get("scope")
						if r_sc_v is Array and not (r_sc_v as Array).is_empty():
							var sc_strs: Array = []
							var has_top: bool = false
							for sc_el in r_sc_v as Array:
								var ss: String = str(sc_el)
								if ss == "own_top_element":
									has_top = true
								sc_strs.append(ss)
							s_rows.append([str(r_d.stat), float(r_d.value), sc_strs, has_top])
						else:
							p_stats.append(str(r_d.stat))
							p_vals.append(float(r_d.value))
			if not p_stats.is_empty():
				plain_lut[tid_k] = [p_stats, p_vals]
			if not s_rows.is_empty():
				scoped_lut[tid_k] = s_rows

	# Pre-cached roll tables (zero per-NPC dict/array churn in roll()).
	var raw_pers: Array = Array(f.get("personality", []))
	var n_pers: int = raw_pers.size()
	var pers_ids := PackedStringArray()
	var pers_weights := PackedFloat64Array()
	var pers_sets := PackedInt32Array()
	var pers_idx := {}
	pers_ids.resize(n_pers)
	pers_weights.resize(n_pers)
	pers_sets.resize(n_pers)
	for i in n_pers:
		var pe: Dictionary = raw_pers[i]
		var pid: String = str(pe.id)
		pers_ids[i] = pid
		pers_weights[i] = float(pe.get("weight", 1.0))
		pers_sets[i] = int(pe.get("set", -1))
		pers_idx[pid] = i
	var pers_block_mask := PackedInt64Array()
	var pers_block_lists: Array = []
	if n_pers <= 62:
		pers_block_mask.resize(n_pers)
		for i in n_pers:
			var mask: int = 1 << i
			var ai: String = pers_ids[i]
			var sa: int = pers_sets[i]
			if sa >= 0:
				for j in n_pers:
					if i == j:
						continue
					var bj: String = pers_ids[j]
					if (ai == "callous" and bj == "cruel") or (ai == "cruel" and bj == "callous"):
						continue
					if sa == pers_sets[j]:
						mask |= (1 << j)
			pers_block_mask[i] = mask
	else:
		pers_block_lists.resize(n_pers)
		for i in n_pers:
			var bl := PackedInt32Array()
			bl.append(i)
			var ai: String = pers_ids[i]
			var sa: int = pers_sets[i]
			if sa >= 0:
				for j in n_pers:
					if i == j:
						continue
					var bj: String = pers_ids[j]
					if (ai == "callous" and bj == "cruel") or (ai == "cruel" and bj == "callous"):
						continue
					if sa == pers_sets[j]:
						bl.append(j)
			pers_block_lists[i] = bl

	var cw_all: Dictionary = f.get("calling_weights", {})
	var cw_sect: Dictionary = cw_all.get("sect_member", {})
	var cw_tan_tu: Dictionary = cw_all.get("tan_tu", {})
	var calling_cache := {}
	for arch in cw_all:
		var base_cw: Dictionary = cw_all[arch] if cw_all[arch] is Dictionary else {}
		calling_cache[str(arch)] = [
			_build_calling_entry(base_cw, cw_sect, false),
			_build_calling_entry(base_cw, cw_sect, true),
		]
	var calling_default: Array = calling_cache.get("tan_tu", [
		_build_calling_entry(cw_tan_tu, cw_sect, false),
		_build_calling_entry(cw_tan_tu, cw_sect, true),
	])

	var raw_fate: Array = Array(f.get("fate", []))
	var n_fate_pool: int = raw_fate.size()
	var fate_ids := PackedStringArray()
	var fate_pairs := PackedStringArray()
	var fate_stat := PackedStringArray()
	var fate_inv := PackedByteArray()
	fate_ids.resize(n_fate_pool)
	fate_pairs.resize(n_fate_pool)
	fate_stat.resize(n_fate_pool)
	fate_inv.resize(n_fate_pool)
	for i in n_fate_pool:
		var fe: Dictionary = raw_fate[i]
		fate_ids[i] = str(fe.id)
		fate_pairs[i] = str(fe.get("pair", ""))
		var f_reads: String = str(fe.get("reads", ""))
		fate_stat[i] = f_reads.split(" ")[0]
		fate_inv[i] = 1 if f_reads.contains("inverse") else 0

	var raw_up: Array = Array(f.get("upbringing", []))
	var up_ids := PackedStringArray()
	up_ids.resize(raw_up.size())
	for i in raw_up.size():
		up_ids[i] = str(raw_up[i].id)

	var wild_kinds_set := {"ruin": true, "secret_realm": true, "abode": true, "blessed_land": true}
	if gd.registry != null and gd.registry.has_file("world_generation"):
		for wk in Array(gd.world_gen().get("continent", {}).get("wild_kinds", [])):
			wild_kinds_set[str(wk)] = true

	var raw_tal: Array = Array(f.get("talent", []))
	var n_tal_fams: int = raw_tal.size()
	var talent_ids := PackedStringArray()
	var talent_stat := PackedStringArray()
	var talent_inv := PackedByteArray()
	talent_ids.resize(n_tal_fams)
	talent_stat.resize(n_tal_fams)
	talent_inv.resize(n_tal_fams)
	for i in n_tal_fams:
		var te: Dictionary = raw_tal[i]
		talent_ids[i] = str(te.id)
		var sk: String = str(te.get("stat", ""))
		talent_stat[i] = sk.split(" ")[0]
		talent_inv[i] = 0 if int(te.get("direction", 1)) > 0 else 1

	var raw_path: Array = Array(f.get("path", []))
	var raw_bonds: Dictionary = f.get("path_root_bonds", {})
	var path_ids := PackedStringArray()
	var path_bonds: Array = []
	var path_ids_no_lc := PackedStringArray()
	path_ids.resize(raw_path.size())
	path_bonds.resize(raw_path.size())
	for i in raw_path.size():
		var pid: String = str(raw_path[i].id)
		path_ids[i] = pid
		var bd: Variant = raw_bonds.get(pid, null)
		if bd is Dictionary and not (bd as Dictionary).is_empty():
			path_bonds[i] = bd
		else:
			path_bonds[i] = null
			path_ids_no_lc.append(pid)

	var health_no_waning := PackedStringArray()
	for he in Array(f.get("health", [])):
		var hid: String = str(he.id)
		if hid != "waning_years":
			health_no_waning.append(hid)

	var raw_life: Array = Array(f.get("lifestyle", []))
	var lifestyle_ids := PackedStringArray()
	lifestyle_ids.resize(raw_life.size())
	for i in raw_life.size():
		lifestyle_ids[i] = str(raw_life[i].id)

	var raw_cop: Array = Array(f.get("coping", []))
	var coping_ids := PackedStringArray()
	coping_ids.resize(raw_cop.size())
	for i in raw_cop.size():
		coping_ids[i] = str(raw_cop[i].id)

	var inh_d: Dictionary = f.get("inherit", {})
	var rc_d: Dictionary = f.get("roll", {})
	var rv2_d: Dictionary = f.get("roll_v2", {})
	var p_any_v: float = float(rc_d.get("p_any", 0.04))
	var p_sec_v: float = float(rc_d.get("p_second", 0.10))
	var pt_arr: Array = Array(rv2_d.get("p_talent", [0.75, 0.22, 0.03]))
	var pti_arr: Array = Array(rv2_d.get("p_tier", [0.70, 0.24, 0.06]))
	var pp_raw: Array = Array(rv2_d.get("p_path", [0.05, 0.20, 0.40, 0.60, 0.60]))
	var p_path_arr := PackedFloat64Array()
	p_path_arr.resize(pp_raw.size())
	for i in pp_raw.size():
		p_path_arr[i] = float(pp_raw[i])

	var out := {
		"by_id": by_id,
		"kind": kind,
		"by_name": by_name,
		"retired_fates": retired_fates,
		"opposed_map": opposed_map,
		"opposed_set": opposed_set,
		"policy_hooks": f.get("policy_hooks", {}),
		"verb_hooks": verb_hooks,
		"verb_side": verb_side,
		"slot_traits": slot_traits,
		"has_neg_artifact_slots": has_neg_art_slots,
		"plain_lut": plain_lut,
		"scoped_lut": scoped_lut,
		"talent_lut": talent_lut,
		"file": f,
		"pers_ids": pers_ids,
		"pers_weights": pers_weights,
		"pers_idx": pers_idx,
		"pers_block_mask": pers_block_mask,
		"pers_block_lists": pers_block_lists,
		"calling_cache": calling_cache,
		"calling_default": calling_default,
		"fate_ids": fate_ids,
		"fate_pairs": fate_pairs,
		"fate_stat": fate_stat,
		"fate_inv": fate_inv,
		"up_ids": up_ids,
		"wild_kinds_set": wild_kinds_set,
		"birth_leans": rv2_d.get("birth_leans", {}),
		"family_leans": rv2_d.get("family_leans", {}),
		"upbringing_cache": {},
		"talent_ids": talent_ids,
		"talent_stat": talent_stat,
		"talent_inv": talent_inv,
		"path_ids": path_ids,
		"path_bonds": path_bonds,
		"path_ids_no_lc": path_ids_no_lc,
		"health_no_waning": health_no_waning,
		"lifestyle_ids": lifestyle_ids,
		"coping_ids": coping_ids,
		"inh_h": float(inh_d.get("h", 0.5)),
		"inh_m_master": float(inh_d.get("m_master", 3.0)),
		"roll_p_any": p_any_v,
		"roll_p2": p_any_v * p_sec_v,
		"roll_g_ref": float(rc_d.get("g_ref", 45.0)),
		"roll_g_lo": float(rc_d.get("g_lo", 0.25)),
		"roll_g_hi": float(rc_d.get("g_hi", 3.0)),
		"n_create_max": int(rv2_d.get("n_create_max", 6)),
		"pt0": float(pt_arr[0]) if pt_arr.size() > 0 else 0.75,
		"pt1": float(pt_arr[1]) if pt_arr.size() > 1 else 0.22,
		"pti0": float(pti_arr[0]) if pti_arr.size() > 0 else 0.70,
		"pti1": float(pti_arr[1]) if pti_arr.size() > 1 else 0.24,
		"p_path": p_path_arr,
		"p_health": float(rv2_d.get("p_health", 0.08)),
		"p_lifestyle": float(rv2_d.get("p_lifestyle", 0.35)),
		"p_coping": float(rv2_d.get("p_coping", 0.03)),
		"coping_fade_seasons": int(rv2_d.get("coping_fade_seasons", 20)),
	}
	_cache_mutex.lock()
	if _cache.size() >= 16:
		var dead: Array = []
		for k_old in _cache:
			if not is_instance_id_valid(int(k_old)) or instance_from_id(int(k_old)) == null:
				dead.append(k_old)
		for k_old in dead:
			_cache.erase(k_old)
		if _cache.size() >= 16:
			_cache.clear()
	_cache[key] = out
	_last_gd_id = key
	_last_cat = out
	_last_frozen = is_frz
	_cache_mutex.unlock()
	return out


## True when two personality traits are opposed. Compassionate is opposed to both Callous and Cruel; Callous and
## Cruel may be held together (Trait list, AC-NT-24).
static func _personality_opposed(cat: Dictionary, a_id: String, b_id: String) -> bool:
	if a_id == b_id or a_id == "" or b_id == "":
		return false
	if (a_id == "callous" and b_id == "cruel") or (a_id == "cruel" and b_id == "callous"):
		return false
	var sa: int = int(cat.by_id.get(a_id, {}).get("set", -1))
	var sb: int = int(cat.by_id.get(b_id, {}).get("set", -2))
	return sa >= 0 and sa == sb


## True when trait [param a_id] and trait [param b_id] are opposed under v1 or v2 opposition rules.
static func is_opposed(gd: GameData, a_id: String, b_id: String) -> bool:
	return _is_opposed(catalogue(gd), a_id, b_id)


static func _is_opposed(cat: Dictionary, a_id: String, b_id: String) -> bool:
	if a_id == "" or b_id == "" or a_id == b_id:
		return false
	var ka: String = str(cat.kind.get(a_id, ""))
	var kb: String = str(cat.kind.get(b_id, ""))
	if ka == "personality" and kb == "personality":
		return _personality_opposed(cat, a_id, b_id)
	if Array(cat.opposed_map.get(a_id, [])).has(b_id):
		return true
	if ka == "fate" and kb == "fate":
		var pa: String = str(cat.by_id.get(a_id, {}).get("pair", ""))
		return pa != "" and pa == str(cat.by_id.get(b_id, {}).get("pair", ""))
	if ka == "gained" and kb == "gained":
		return str(cat.by_id.get(a_id, {}).get("opposed", "")) == b_id \
			or str(cat.by_id.get(b_id, {}).get("opposed", "")) == a_id
	return false


static func _empty_record() -> Dictionary:
	return {
		"personality": [],
		"calling": "",
		"fate": [],
		"gained": [],
		"upbringing": "",
		"talent": [],
		"path": [],
		"lifestyle": "",
		"health": [],
		"coping": {},
	}


static func _ensure_record(person: Dictionary) -> Dictionary:
	if not person.has("npc_traits") or not (person.npc_traits is Dictionary):
		person["npc_traits"] = _empty_record()
		return person.npc_traits
	var nt: Dictionary = person.npc_traits
	for k in ["personality", "fate", "gained", "talent", "path", "health"]:
		if not nt.has(k):
			nt[k] = []
	for k in ["calling", "upbringing", "lifestyle"]:
		if not nt.has(k):
			nt[k] = ""
	if not nt.has("coping") or nt.coping == null:
		nt["coping"] = {}
	return nt


static func _unwrap_traits(entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		return {}
	var d: Dictionary = entry
	if d.has("npc_traits") and d.npc_traits is Dictionary:
		return d.npc_traits
	return d


static func _norm_str_array(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for x in raw:
			var s: String = str(x).strip_edges()
			if s != "":
				out.append(s)
	elif raw is String:
		var s: String = (raw as String).strip_edges()
		if s != "":
			out.append(s)
	return out


static func _norm_coping(raw: Variant, cat: Dictionary, now: int, fade_c: int) -> Dictionary:
	if raw == null:
		return {}
	if raw is String:
		var s: String = (raw as String).strip_edges()
		if s == "":
			return {}
		var cid: String = str(cat.by_name.get(s.to_lower(), ""))
		if cid == "" or str(cat.kind.get(cid, "")) != "coping":
			return {}
		return {"id": cid, "expires": now + fade_c, "refreshes": 0, "hardened": false}
	if raw is Dictionary:
		var d: Dictionary = raw
		if d.is_empty():
			return {}
		var cid: String = str(cat.by_name.get(str(d.get("id", "")).strip_edges().to_lower(), ""))
		if cid == "" or str(cat.kind.get(cid, "")) != "coping":
			return {}
		var hardened: bool = bool(d.get("hardened", false))
		var out := {"id": cid, "refreshes": int(d.get("refreshes", 0)), "hardened": hardened}
		if not hardened:
			out["expires"] = int(d.get("expires", now + fade_c))
		return out
	return {}


## F4b root bond check for a path trait against [param linh_can] ([LinhCan] or root dict, or null).
static func path_bond_met(gd: GameData, path_id: String, linh_can: Variant) -> bool:
	var bond: Dictionary = catalogue(gd).file.get("path_root_bonds", {}).get(path_id, {})
	if bond.is_empty():
		return true
	return _path_bond_dict_met(bond, linh_can)


static func _path_bond_dict_met(bond: Dictionary, linh_can: Variant) -> bool:
	if linh_can == null:
		return false
	if bond.has("any"):
		for e in bond.any:
			if _lc_has(linh_can, str(e)):
				return true
		return false
	if bond.has("any_group"):
		for grp in bond.any_group:
			var ok: bool = true
			for e in grp:
				if not _lc_has(linh_can, str(e)):
					ok = false
					break
			if ok:
				return true
		return false
	if bool(bond.get("single_base", false)):
		return _lc_base_count(linh_can) == 1
	return true


static func _lc_has(lc: Variant, el_id: String) -> bool:
	if lc is LinhCan:
		return (lc as LinhCan).has(el_id)
	if lc is Dictionary:
		var d: Dictionary = lc
		return Dictionary(d.get("elements", {})).has(el_id) or Dictionary(d.get("variants", {})).has(el_id)
	return false


static func _lc_base_count(lc: Variant) -> int:
	if lc is LinhCan:
		return (lc as LinhCan).base_count()
	if lc is Dictionary:
		return Dictionary((lc as Dictionary).get("elements", {})).size()
	return 0


static func _lc_purity(lc: Variant, el_id: String) -> float:
	if lc is LinhCan:
		return (lc as LinhCan).purity(el_id)
	if lc is Dictionary:
		var d: Dictionary = lc
		var r: float = float(Dictionary(d.get("road", {})).get(el_id, 0.0))
		var els: Dictionary = d.get("elements", {})
		if els.has(el_id):
			return float(els[el_id]) + r
		return float(Dictionary(d.get("variants", {})).get(el_id, 0.0)) + r
	return 0.0


static func _lc_owns_base(lc: Variant, el_id: String) -> bool:
	if lc is LinhCan:
		return (lc as LinhCan).elements.has(el_id)
	if lc is Dictionary:
		return Dictionary((lc as Dictionary).get("elements", {})).has(el_id)
	return false


## Resolves One-element devotee's [code]own_top_element[/code] placeholder to the holder's highest-purity owned base
## element (tie order Kim, Mộc, Thủy, Hỏa, Thổ), or "" when the root has no owned base element (rule 7, AC-NT-54).
static func own_top_element(linh_can: Variant) -> String:
	if linh_can == null:
		return ""
	var best: String = ""
	var best_p: float = -1.0
	for el in BASE_ELEMENT_ORDER:
		if _lc_owns_base(linh_can, el):
			var p: float = _lc_purity(linh_can, el)
			if best == "" or p > best_p:
				best = el
				best_p = p
	return best


## F5b: inherits talent families with drift from 1 or 2 parent trait records ([param parents]), keyed on
## [code]inherit_talent:<key>:<fid>[/code] and [code]talent_drift:<key>:<fid>[/code]. A gift and its opposed flaw
## both inherited cancel both; families opposed to [param held_fates] are dropped; if more than 2 remain, keeps the
## top 2 by descending tier (ties broken by catalogue order).
static func inherit_talents(gd: GameData, key: String, parents: Array, held_fates: Array = []) -> Array:
	if parents.is_empty():
		return []
	return _inherit_talents_inner(catalogue(gd), key, parents, held_fates, RandomNumberGenerator.new())


static func _inherit_talents_inner(cat: Dictionary, key: String, parents: Array, held_fates: Array, r: RandomNumberGenerator) -> Array:
	if parents.is_empty():
		return []
	var f: Dictionary = cat.file
	var inh: Dictionary = f.get("inherit", {})
	var p_one: float = float(inh.get("talent_one", 0.35))
	var p_both: float = float(inh.get("talent_both", 0.65))
	var drift_w: Array = Array(inh.get("talent_drift", [0.40, 0.45, 0.15]))
	var w_neg: float = float(drift_w[0]) if drift_w.size() > 0 else 0.40
	var w_zero: float = float(drift_w[1]) if drift_w.size() > 1 else 0.45
	var p_count := {}
	var p_best := {}
	for par in parents:
		var nt: Dictionary = _unwrap_traits(par)
		if nt.is_empty():
			continue
		var seen_parent := {}
		for entry in nt.get("talent", []):
			if not (entry is Dictionary):
				continue
			var fid: String = str(entry.get("id", ""))
			if fid == "" or str(cat.kind.get(fid, "")) != "talent" or seen_parent.has(fid):
				continue
			seen_parent[fid] = true
			var tier: int = clampi(int(entry.get("tier", 1)), 1, 3)
			p_count[fid] = int(p_count.get(fid, 0)) + 1
			p_best[fid] = maxi(int(p_best.get(fid, 0)), tier)
	if p_count.is_empty():
		return []
	var fams: PackedStringArray = cat.talent_ids
	var inherited: Array = []
	for idx in fams.size():
		var fid: String = fams[idx]
		var cnt: int = int(p_count.get(fid, 0))
		if cnt <= 0:
			continue
		var p_inh: float = p_both if cnt >= 2 else p_one
		r.seed = RngUtils.stable_hash("inherit_talent:%s:%s" % [key, fid])
		if r.randf() >= p_inh:
			continue
		var k0: int = int(p_best[fid])
		r.seed = RngUtils.stable_hash("talent_drift:%s:%s" % [key, fid])
		var u_dr: float = r.randf()
		var delta: int = -1 if u_dr < w_neg else (0 if u_dr < w_neg + w_zero else 1)
		var k: int = mini(3, k0 + delta)
		if k >= 1:
			inherited.append({"id": fid, "tier": k, "_ord": idx})
	# Cancel both sides when both a talent gift and its opposed flaw are inherited.
	var held_ids := {}
	for e in inherited:
		held_ids[str(e.id)] = true
	var cancelled := {}
	for e in inherited:
		var fid: String = str(e.id)
		for opp in Array(cat.opposed_map.get(fid, [])):
			if held_ids.has(str(opp)):
				cancelled[fid] = true
				cancelled[str(opp)] = true
	var kept: Array = []
	for e in inherited:
		var fid: String = str(e.id)
		if cancelled.has(fid):
			continue
		var fate_conflict: bool = false
		for hf in held_fates:
			if _is_opposed(cat, fid, str(hf)):
				fate_conflict = true
				break
		if not fate_conflict:
			kept.append(e)
	if kept.size() > 2:
		kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.tier) != int(b.tier):
				return int(a.tier) > int(b.tier)
			return int(a._ord) < int(b._ord))
		kept = kept.slice(0, 2)
	var out: Array = []
	for e in kept:
		out.append({"id": str(e.id), "tier": int(e.tier)})
	return out


static func _g_f_fast(stat_k: String, is_inv: bool, talents: Dictionary, g_ref: float, g_lo: float, g_hi: float) -> float:
	if stat_k == "":
		return 1.0
	var tv: Variant = talents.get(stat_k, null)
	if tv == null:
		return 1.0
	var t: float = maxf(float(tv), 1e-6)
	var v: float = g_ref / t if is_inv else t / g_ref
	return clampf(v, g_lo, g_hi)


## F4 + F5 + F5b + F4b: rolls a person's traits from keyed streams on [param key] (world seed + person id):
## 3 non-opposed personality traits (F5 parent inheritance + F4 weighted fill with m_master on
## [param master_personality]), 1 calling, 0-2 kept fate-given traits, F5b inherited talents, and F4b v2 kinds
## (1 upbringing, then optional talent, path, health, lifestyle, coping up to n_create_max).
## [param opts] keys (all optional): realm_index, linh_can, birthplace_kind, family_kind, parents, now.
static func roll(gd: GameData, key: String, archetype: String, sect_member: bool, master_personality: Array = [],
		talents: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	_ensure_hash_constants()
	var cat := catalogue(gd)
	var pers_ids: PackedStringArray = cat.pers_ids
	var pers_weights: PackedFloat64Array = cat.pers_weights
	var pers_idx: Dictionary = cat.pers_idx
	var n_pers: int = pers_ids.size()
	var use_bitmask: bool = n_pers <= 62
	var avail_mask: int = (1 << n_pers) - 1 if use_bitmask else 0
	var pers_block_mask: PackedInt64Array = cat.pers_block_mask
	var avail_bytes := PackedByteArray()
	var pers_block_lists: Array = cat.pers_block_lists
	if not use_bitmask:
		avail_bytes.resize(n_pers)
		avail_bytes.fill(1)

	var pers: Array = []
	var parents_v: Variant = opts.get("parents", null)
	var parents: Array = parents_v as Array if parents_v is Array else []
	var r := RandomNumberGenerator.new()

	# F5: personality inheritance per known parent on keyed stream inherit:<key>:<pi>
	if not parents.is_empty():
		var h_pers: float = float(cat.inh_h)
		var by_id: Dictionary = cat.by_id
		for pi in parents.size():
			if pers.size() >= 3:
				break
			var p_nt: Dictionary = _unwrap_traits(parents[pi])
			var p_pers_v: Variant = p_nt.get("personality", null)
			if not (p_pers_v is Array) or (p_pers_v as Array).is_empty():
				continue
			r.seed = RngUtils.stable_hash("inherit:%s:%d" % [key, pi])
			if r.randf() >= h_pers:
				continue
			var cands: Array = []
			for pid in p_pers_v as Array:
				var s_pid: String = str(pid)
				if not by_id.has(s_pid) or pers.has(s_pid):
					continue
				var opp: bool = false
				for held_p in pers:
					if _personality_opposed(cat, s_pid, str(held_p)):
						opp = true
						break
				if not opp:
					cands.append(s_pid)
			if not cands.is_empty():
				var chosen: String = str(cands[r.randi_range(0, cands.size() - 1)])
				pers.append(chosen)
				var c_idx_v: Variant = pers_idx.get(chosen, null)
				if c_idx_v != null:
					var ci: int = int(c_idx_v)
					if use_bitmask:
						avail_mask &= ~pers_block_mask[ci]
					else:
						for bi in (pers_block_lists[ci] as PackedInt32Array):
							avail_bytes[bi] = 0

	var key_bytes: PackedByteArray = key.to_utf8_buffer()
	r.seed = RngUtils.stable_hash_bytes(_h_traits_pfx, key_bytes)
	var m_master: float = float(cat.inh_m_master)   # F5: a master known at creation
	if pers.size() < 3 and n_pers > 0:
		if use_bitmask:
			var master_mask: int = 0
			for mp in master_personality:
				var mi_v: Variant = pers_idx.get(str(mp), null)
				if mi_v != null:
					master_mask |= (1 << int(mi_v))
			while pers.size() < 3 and avail_mask != 0:
				var total: float = 0.0
				var last_pos: int = -1
				var has_bad: bool = false
				if master_mask == 0:
					for i in n_pers:
						if (avail_mask & (1 << i)) == 0:
							continue
						var raw_w: float = pers_weights[i]
						if not is_finite(raw_w):
							has_bad = true
							break
						var w: float = raw_w if raw_w > 0.0 else 0.0
						total += w
						if w > 0.0:
							last_pos = i
				else:
					for i in n_pers:
						if (avail_mask & (1 << i)) == 0:
							continue
						var raw_w: float = pers_weights[i] * m_master if (master_mask & (1 << i)) != 0 else pers_weights[i]
						if not is_finite(raw_w):
							has_bad = true
							break
						var w: float = raw_w if raw_w > 0.0 else 0.0
						total += w
						if w > 0.0:
							last_pos = i
				if has_bad or total <= 0.0 or not is_finite(total) or last_pos < 0:
					break
				var roll_v: float = r.randf() * total
				var picked_i: int = last_pos
				if master_mask == 0:
					for i in n_pers:
						if (avail_mask & (1 << i)) == 0:
							continue
						var raw_w: float = pers_weights[i]
						roll_v -= raw_w if raw_w > 0.0 else 0.0
						if roll_v < 0.0:
							picked_i = i
							break
				else:
					for i in n_pers:
						if (avail_mask & (1 << i)) == 0:
							continue
						var raw_w: float = pers_weights[i] * m_master if (master_mask & (1 << i)) != 0 else pers_weights[i]
						roll_v -= raw_w if raw_w > 0.0 else 0.0
						if roll_v < 0.0:
							picked_i = i
							break
				pers.append(pers_ids[picked_i])
				avail_mask &= ~pers_block_mask[picked_i]
		else:
			var master_bytes := PackedByteArray()
			master_bytes.resize(n_pers)
			master_bytes.fill(0)
			for mp in master_personality:
				var mi_v: Variant = pers_idx.get(str(mp), null)
				if mi_v != null:
					master_bytes[int(mi_v)] = 1
			while pers.size() < 3:
				var total: float = 0.0
				var last_pos: int = -1
				var has_bad: bool = false
				for i in n_pers:
					if avail_bytes[i] == 0:
						continue
					var raw_w: float = pers_weights[i] * m_master if master_bytes[i] != 0 else pers_weights[i]
					if not is_finite(raw_w):
						has_bad = true
						break
					var w: float = raw_w if raw_w > 0.0 else 0.0
					total += w
					if w > 0.0:
						last_pos = i
				if has_bad or total <= 0.0 or not is_finite(total) or last_pos < 0:
					break
				var roll_v: float = r.randf() * total
				var picked_i: int = last_pos
				for i in n_pers:
					if avail_bytes[i] == 0:
						continue
					var raw_w: float = pers_weights[i] * m_master if master_bytes[i] != 0 else pers_weights[i]
					roll_v -= raw_w if raw_w > 0.0 else 0.0
					if roll_v < 0.0:
						picked_i = i
						break
				pers.append(pers_ids[picked_i])
				for bi in (pers_block_lists[picked_i] as PackedInt32Array):
					avail_bytes[bi] = 0

	var calling: String = ""
	var c_pair: Array = cat.calling_cache.get(archetype, cat.calling_default) as Array
	var c_ent: Dictionary = c_pair[1 if sect_member else 0]
	if bool(c_ent.valid):
		var cw_arr: PackedFloat64Array = c_ent.weights
		var roll_c: float = r.randf() * float(c_ent.total)
		var c_idx: int = int(c_ent.last_pos)
		for i in cw_arr.size():
			roll_c -= cw_arr[i]
			if roll_c < 0.0:
				c_idx = i
				break
		calling = (c_ent.ids as PackedStringArray)[c_idx]

	var fate: Array = []
	var g_ref: float = float(cat.roll_g_ref)
	var g_lo: float = float(cat.roll_g_lo)
	var g_hi: float = float(cat.roll_g_hi)
	var u: float = r.randf()
	var n_fate: int = 2 if u < float(cat.roll_p2) else (1 if u < float(cat.roll_p_any) else 0)
	if n_fate > 0:
		var fate_ids: PackedStringArray = cat.fate_ids
		var n_f_pool: int = fate_ids.size()
		if n_f_pool > 0:
			var fate_pairs: PackedStringArray = cat.fate_pairs
			var fate_stat: PackedStringArray = cat.fate_stat
			var fate_inv: PackedByteArray = cat.fate_inv
			var used_pair: String = ""
			var has_used_pair: bool = false
			var f_weights := PackedFloat64Array()
			f_weights.resize(n_f_pool)
			for _fi in n_fate:
				var total_f: float = 0.0
				var last_f: int = -1
				var has_bad_f: bool = false
				for j in n_f_pool:
					if has_used_pair and fate_pairs[j] == used_pair:
						f_weights[j] = -1.0
						continue
					var raw_fw: float = _g_f_fast(fate_stat[j], fate_inv[j] != 0, talents, g_ref, g_lo, g_hi)
					if not is_finite(raw_fw):
						has_bad_f = true
						break
					var fw: float = raw_fw if raw_fw > 0.0 else 0.0
					f_weights[j] = fw
					total_f += fw
					if fw > 0.0:
						last_f = j
				if has_bad_f or total_f <= 0.0 or not is_finite(total_f) or last_f < 0:
					break
				var roll_f: float = r.randf() * total_f
				var pick_fi: int = last_f
				for j in n_f_pool:
					var fw2: float = f_weights[j]
					if fw2 < 0.0:
						continue
					roll_f -= fw2
					if roll_f < 0.0:
						pick_fi = j
						break
				fate.append(fate_ids[pick_fi])
				used_pair = fate_pairs[pick_fi]
				has_used_pair = true

	# F5b: inherited talents (never skipped by n_create_max)
	var talent: Array = [] if parents.is_empty() else _inherit_talents_inner(cat, key, parents, fate, r)
	var n_inh: int = talent.size()

	# F4b: v2 creation roll on separate keyed stream per kind (sharing pre-hashed traits_v2:<key> prefix)
	var h_v2_base: int = RngUtils.stable_hash_bytes(_h_traits_v2_pfx, key_bytes)
	var upbringing: String = _roll_upbringing(cat, h_v2_base, opts, parents, r)
	var n_now: int = pers.size() + (1 if calling != "" else 0) + (1 if upbringing != "" else 0) + fate.size() + n_inh
	var n_max: int = int(cat.n_create_max)

	# Talent roll
	r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_talent)
	var ut: float = r.randf()
	var pt0: float = float(cat.pt0)
	var n_t: int = 0 if ut < pt0 else (1 if ut < pt0 + float(cat.pt1) else 2)
	var want_t: int = maxi(n_t, n_inh)
	if talent.size() < want_t and n_now < n_max:
		var talent_ids: PackedStringArray = cat.talent_ids
		var n_tal_fams: int = talent_ids.size()
		if n_tal_fams > 0:
			var pti0: float = float(cat.pti0)
			var pti01: float = pti0 + float(cat.pti1)
			var talent_stat: PackedStringArray = cat.talent_stat
			var talent_inv: PackedByteArray = cat.talent_inv
			var opp_set: Dictionary = cat.opposed_set
			var t_weights := PackedFloat64Array()
			t_weights.resize(n_tal_fams)
			var t_elig := PackedByteArray()
			t_elig.resize(n_tal_fams)
			while talent.size() < want_t and n_now < n_max:
				var total_t: float = 0.0
				var last_t: int = -1
				var has_bad_t: bool = false
				for ti in n_tal_fams:
					var fid: String = talent_ids[ti]
					var blocked: bool = false
					var f_opp: Variant = opp_set.get(fid, null)
					for held_t in talent:
						var hfid: String = str(held_t.id)
						if hfid == fid or (f_opp != null and (f_opp as Dictionary).has(hfid)):
							blocked = true
							break
					if not blocked and not fate.is_empty() and f_opp != null:
						var f_opp_d: Dictionary = f_opp as Dictionary
						for hf in fate:
							if f_opp_d.has(str(hf)):
								blocked = true
								break
					if blocked:
						t_elig[ti] = 0
						continue
					t_elig[ti] = 1
					var raw_tw: float = _g_f_fast(talent_stat[ti], talent_inv[ti] != 0, talents, g_ref, g_lo, g_hi)
					if not is_finite(raw_tw):
						has_bad_t = true
						break
					var tw: float = raw_tw if raw_tw > 0.0 else 0.0
					t_weights[ti] = tw
					total_t += tw
					if tw > 0.0:
						last_t = ti
				if has_bad_t or total_t <= 0.0 or not is_finite(total_t) or last_t < 0:
					break
				var roll_t: float = r.randf() * total_t
				var pick_ti: int = last_t
				for ti in n_tal_fams:
					if t_elig[ti] == 0:
						continue
					roll_t -= t_weights[ti]
					if roll_t < 0.0:
						pick_ti = ti
						break
				var uti: float = r.randf()
				var tier: int = 1 if uti < pti0 else (2 if uti < pti01 else 3)
				talent.append({"id": talent_ids[pick_ti], "tier": tier})
				n_now += 1

	# Path roll
	var paths: Array = []
	if n_now < n_max:
		r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_path)
		var pp: PackedFloat64Array = cat.p_path
		var p_chance: float = pp[clampi(int(opts.get("realm_index", 0)), 0, pp.size() - 1)] if not pp.is_empty() else 0.0
		if r.randf() < p_chance:
			var lc: Variant = opts.get("linh_can", null)
			if lc == null:
				var p_no_lc: PackedStringArray = cat.path_ids_no_lc
				if not p_no_lc.is_empty():
					paths.append(p_no_lc[r.randi_range(0, p_no_lc.size() - 1)])
					n_now += 1
			else:
				var path_ids: PackedStringArray = cat.path_ids
				var path_bonds: Array = cat.path_bonds
				var p_cands := PackedStringArray()
				for i in path_ids.size():
					var bd: Variant = path_bonds[i]
					if bd == null or _path_bond_dict_met(bd as Dictionary, lc):
						p_cands.append(path_ids[i])
				if not p_cands.is_empty():
					paths.append(p_cands[r.randi_range(0, p_cands.size() - 1)])
					n_now += 1

	# Health roll (excluding waning_years)
	var health: Array = []
	if n_now < n_max:
		r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_health)
		if r.randf() < float(cat.p_health):
			var h_cands: PackedStringArray = cat.health_no_waning
			if not h_cands.is_empty():
				health.append(h_cands[r.randi_range(0, h_cands.size() - 1)])
				n_now += 1

	# Lifestyle roll
	var lifestyle: String = ""
	if n_now < n_max:
		r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_lifestyle)
		if r.randf() < float(cat.p_lifestyle):
			var l_cands: PackedStringArray = cat.lifestyle_ids
			if not l_cands.is_empty():
				lifestyle = l_cands[r.randi_range(0, l_cands.size() - 1)]
				n_now += 1

	# Coping roll
	var coping: Dictionary = {}
	if n_now < n_max:
		r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_coping)
		if r.randf() < float(cat.p_coping):
			var c_cands: PackedStringArray = cat.coping_ids
			if not c_cands.is_empty():
				var cid: String = c_cands[r.randi_range(0, c_cands.size() - 1)]
				coping = {"id": cid, "expires": int(opts.get("now", 0)) + int(cat.coping_fade_seasons), "refreshes": 0, "hardened": false}
				n_now += 1

	return {
		"personality": pers,
		"calling": calling,
		"fate": fate,
		"gained": [],
		"upbringing": upbringing,
		"talent": talent,
		"path": paths,
		"lifestyle": lifestyle,
		"health": health,
		"coping": coping,
	}


static func _roll_upbringing(cat: Dictionary, h_v2_base: int, opts: Dictionary, parents: Array, r: RandomNumberGenerator) -> String:
	var up_ids: PackedStringArray = cat.up_ids
	var n_up: int = up_ids.size()
	if n_up == 0:
		return ""
	r.seed = RngUtils.stable_hash_bytes(h_v2_base, _b_upbringing)
	var birth_leans_all: Dictionary = cat.birth_leans
	var bp_kind: String = str(opts.get("birthplace_kind", ""))
	if bp_kind != "" and not birth_leans_all.has(bp_kind):
		if (cat.wild_kinds_set as Dictionary).has(bp_kind):
			bp_kind = "wild"
	var fam_kind: String = str(opts.get("family_kind", ""))
	if fam_kind == "" and not parents.is_empty():
		fam_kind = "cultivating"
	var fam_leans_all: Dictionary = cat.family_leans
	var bp_key: String = bp_kind if birth_leans_all.has(bp_kind) else "__none__"
	var fam_key: String = fam_kind if fam_leans_all.has(fam_kind) else "__none__"
	var ckey: String = bp_key + "|" + fam_key
	var up_cache: Dictionary = cat.upbringing_cache
	var ent_v: Variant = up_cache.get(ckey, null)
	var ent: Dictionary
	if ent_v is Dictionary:
		ent = ent_v as Dictionary
	else:
		var b_leans: Dictionary = birth_leans_all.get(bp_kind, {})
		var f_leans: Dictionary = fam_leans_all.get(fam_kind, {})
		var weights := PackedFloat64Array()
		weights.resize(n_up)
		var total: float = 0.0
		var last_pos: int = -1
		var valid: bool = true
		for i in n_up:
			var uid: String = up_ids[i]
			var raw: float = maxf(float(b_leans.get(uid, 1.0)) * float(f_leans.get(uid, 1.0)), 0.0)
			if not is_finite(raw):
				valid = false
				weights[i] = 0.0
				continue
			weights[i] = raw
			total += raw
			if raw > 0.0:
				last_pos = i
		if total <= 0.0 or not is_finite(total) or last_pos < 0:
			valid = false
		ent = {"weights": weights, "total": total, "last_pos": last_pos, "valid": valid}
		up_cache[ckey] = ent
	if not bool(ent.valid):
		return ""
	var w_arr: PackedFloat64Array = ent.weights
	var roll_u: float = r.randf() * float(ent.total)
	var pick_i: int = int(ent.last_pos)
	for i in n_up:
		roll_u -= w_arr[i]
		if roll_u < 0.0:
			pick_i = i
			break
	return up_ids[pick_i]


## F4's g_f of a fate-given trait or talent family whose catalogue "reads" is [param reads] ("khi_van" or
## "khi_van (inverse)") for a person with talents [param talents] (thiên phú, before trait rows):
## clamp(t / g_ref, lo, hi), or its inverse.
static func g_f(rc: Dictionary, reads: String, talents: Dictionary) -> float:
	var key: String = reads.split(" ")[0]
	if not talents.has(key):
		return 1.0
	var t: float = maxf(float(talents[key]), 1e-6)
	var ref: float = float(rc.get("g_ref", 45.0))
	var v: float = ref / t if reads.contains("inverse") else t / ref
	return clampf(v, float(rc.get("g_lo", 0.25)), float(rc.get("g_hi", 3.0)))


## Migrates any retired v1 fate ids/names in [param nt]'s [code]fate[/code] list into [code]talent[/code] tiers
## (rule 2, AC-NT-49). Keeps the higher tier when the family is already held and drops any opposed family cleanly.
static func migrate_retired_fates(gd: GameData, nt: Dictionary) -> Dictionary:
	var cat := catalogue(gd)
	var raw_fates: Array = Array(nt.get("fate", []))
	var talents: Array = []
	for entry in nt.get("talent", []):
		if entry is Dictionary:
			var tid: String = str(cat.by_name.get(str(entry.get("id", "")).strip_edges().to_lower(), ""))
			if tid != "" and str(cat.kind.get(tid, "")) == "talent":
				talents.append({"id": tid, "tier": clampi(int(entry.get("tier", 1)), 1, 3)})
	var new_fate: Array = []
	for raw in raw_fates:
		var key_low: String = str(raw).strip_edges().to_lower()
		if key_low == "":
			continue
		if cat.retired_fates.has(key_low):
			var conv: Dictionary = cat.retired_fates[key_low]
			var tid: String = str(conv.id)
			var tier: int = clampi(int(conv.tier), 1, 3)
			var merged: bool = false
			for existing in talents:
				if str(existing.id) == tid:
					existing["tier"] = maxi(int(existing.tier), tier)
					merged = true
					break
			if not merged:
				talents = talents.filter(func(e): return not _is_opposed(cat, tid, str(e.id)))
				talents.append({"id": tid, "tier": tier})
			continue
		var fid: String = str(cat.by_name.get(key_low, ""))
		if fid != "" and str(cat.kind.get(fid, "")) == "fate" and not new_fate.has(fid):
			var conflict: bool = false
			for ef in new_fate:
				if _is_opposed(cat, fid, str(ef)):
					conflict = true
					break
			if not conflict:
				new_fate.append(fid)
	# Ensure no talent conflicts with a kept fate.
	if not new_fate.is_empty():
		talents = talents.filter(func(e):
			for hf in new_fate:
				if _is_opposed(cat, str(e.id), str(hf)):
					return false
			return true)
	nt["fate"] = new_fate
	nt["talent"] = talents
	return nt


## The cast's authored traits (v1 personality, calling, fate_given + v2 upbringing, talent, path, lifestyle, health,
## coping) normalized to catalogue ids, with retired v1 fates migrated to talent tiers (AC-NT-49).
static func from_authored(gd: GameData, authored: Dictionary, now: int = 0) -> Dictionary:
	var cat := catalogue(gd)
	var rv2: Dictionary = cat.file.get("roll_v2", {})
	var fade_c: int = int(rv2.get("coping_fade_seasons", 20))
	var pers: Array = []
	for n in authored.get("personality", []):
		var id: String = str(cat.by_name.get(str(n).strip_edges().to_lower(), ""))
		if id != "" and str(cat.kind.get(id, "")) == "personality" and not pers.has(id):
			pers.append(id)
	var calling: String = str(cat.by_name.get(str(authored.get("calling", "")).strip_edges().to_lower(), ""))
	if calling != "" and str(cat.kind.get(calling, "")) != "callings":
		calling = ""
	var raw_fates: Array = Array(authored.get("fate_given", authored.get("fate", [])))
	var upbringing: String = str(cat.by_name.get(str(authored.get("upbringing", "")).strip_edges().to_lower(), ""))
	if upbringing != "" and str(cat.kind.get(upbringing, "")) != "upbringing":
		upbringing = ""
	var talents_out: Array = []
	for entry in authored.get("talent", []):
		if entry is Dictionary:
			var tid: String = str(cat.by_name.get(str(entry.get("id", "")).strip_edges().to_lower(), ""))
			if tid == "" or str(cat.kind.get(tid, "")) != "talent":
				continue
			var tier: int = clampi(int(entry.get("tier", 1)), 1, 3)
			var dup: bool = false
			var opp: bool = false
			for ex in talents_out:
				if str(ex.id) == tid:
					ex["tier"] = maxi(int(ex.tier), tier)
					dup = true
					break
				if _is_opposed(cat, tid, str(ex.id)):
					opp = true
					break
			if not dup and not opp:
				talents_out.append({"id": tid, "tier": tier})
	var paths: Array = []
	for raw_p in _norm_str_array(authored.get("path", [])):
		var pid: String = str(cat.by_name.get(str(raw_p).to_lower(), ""))
		if pid == "" or str(cat.kind.get(pid, "")) != "path" or paths.has(pid):
			continue
		var opp: bool = false
		for ep in paths:
			if _is_opposed(cat, pid, str(ep)):
				opp = true
				break
		if not opp:
			paths.append(pid)
	var lifestyle: String = str(cat.by_name.get(str(authored.get("lifestyle", "")).strip_edges().to_lower(), ""))
	if lifestyle != "" and str(cat.kind.get(lifestyle, "")) != "lifestyle":
		lifestyle = ""
	var health: Array = []
	for raw_h in _norm_str_array(authored.get("health", [])):
		var hid: String = str(cat.by_name.get(str(raw_h).to_lower(), ""))
		if hid != "" and str(cat.kind.get(hid, "")) == "health" and not health.has(hid):
			health.append(hid)
	var coping: Dictionary = _norm_coping(authored.get("coping", null), cat, now, fade_c)
	var out := {
		"personality": pers,
		"calling": calling,
		"fate": raw_fates,
		"gained": [],
		"upbringing": upbringing,
		"talent": talents_out,
		"path": paths,
		"lifestyle": lifestyle,
		"health": health,
		"coping": coping,
	}
	return migrate_retired_fates(gd, out)


## F2: the weight of a choice tagged [param tags] for [param person]: [param base] times the product of every held
## trait's weight on every tag (catalogue; unlisted pairs 1.0), clamped to [m_lo, m_hi]; 0 when any weight is the
## catalogue's never (0). Includes the 15 behaviour-shaping v2 traits (rule 8, AC-NT-51).
static func choice_weight(gd: GameData, person: Dictionary, tags: Array, base: float = 1.0) -> float:
	var cat := catalogue(gd)
	var c: Dictionary = cat.file.get("choice", {})
	var m: float = 1.0
	for id in held(person):
		var tw: Dictionary = cat.by_id.get(str(id), {}).get("tags", {})
		for g in tags:
			var gs: String = str(g)
			if tw.has(gs):
				if float(tw[gs]) <= 0.0:
					return 0.0
				m *= float(tw[gs])
	return base * clampf(m, float(c.get("m_lo", 0.1)), float(c.get("m_hi", 5.0)))


## F7: counts how many held traits align with vs against a choice tagged [param tags]: per held trait, product p_t;
## never or p_t < 0.99 counts against, p_t > 1.01 counts with, [0.99, 1.01] counts neither.
## Returns {"with": n_with, "against": n_against}.
static func choice_alignment(gd: GameData, person: Dictionary, tags: Array) -> Dictionary:
	var cat := catalogue(gd)
	var n_with: int = 0
	var n_against: int = 0
	for id in held(person):
		var tw: Dictionary = cat.by_id.get(str(id), {}).get("tags", {})
		if tw.is_empty():
			continue
		var p_t: float = 1.0
		var is_never: bool = false
		for g in tags:
			var gs: String = str(g)
			if tw.has(gs):
				var w: float = float(tw[gs])
				if w <= 0.0:
					is_never = true
					break
				p_t *= w
		if is_never or p_t < 0.99:
			n_against += 1
		elif p_t > 1.01:
			n_with += 1
	return {"with": n_with, "against": n_against}


static func _collect_tag_dicts(by_id: Dictionary, person: Dictionary) -> Array:
	var out: Array = []
	var nt_v: Variant = person.get("npc_traits")
	if not (nt_v is Dictionary) or (nt_v as Dictionary).is_empty():
		return out
	var nt: Dictionary = nt_v as Dictionary
	var pv: Variant = nt.get("personality")
	if pv is Array:
		for raw_id in pv as Array:
			var t_v: Variant = by_id.get(str(raw_id))
			if t_v is Dictionary:
				var tw_v: Variant = (t_v as Dictionary).get("tags")
				if tw_v is Dictionary and not (tw_v as Dictionary).is_empty():
					out.append(tw_v)
	var cal_v: Variant = nt.get("calling")
	if cal_v != null:
		var cal: String = str(cal_v)
		if cal != "":
			var tc: Variant = by_id.get(cal)
			if tc is Dictionary:
				var twc: Variant = (tc as Dictionary).get("tags")
				if twc is Dictionary and not (twc as Dictionary).is_empty():
					out.append(twc)
	var fv: Variant = nt.get("fate")
	if fv is Array:
		for raw_f in fv as Array:
			var tf: Variant = by_id.get(str(raw_f))
			if tf is Dictionary:
				var twf: Variant = (tf as Dictionary).get("tags")
				if twf is Dictionary and not (twf as Dictionary).is_empty():
					out.append(twf)
	var gv: Variant = nt.get("gained")
	if gv is Array:
		for raw_g in gv as Array:
			var gid: String = str((raw_g as Dictionary).get("id", "")) if raw_g is Dictionary else str(raw_g)
			if gid != "":
				var tg: Variant = by_id.get(gid)
				if tg is Dictionary:
					var twg: Variant = (tg as Dictionary).get("tags")
					if twg is Dictionary and not (twg as Dictionary).is_empty():
						out.append(twg)
	var up_v: Variant = nt.get("upbringing")
	if up_v != null:
		var up: String = str(up_v)
		if up != "":
			var tu: Variant = by_id.get(up)
			if tu is Dictionary:
				var twu: Variant = (tu as Dictionary).get("tags")
				if twu is Dictionary and not (twu as Dictionary).is_empty():
					out.append(twu)
	var tal_v: Variant = nt.get("talent")
	if tal_v is Array:
		for entry in tal_v as Array:
			var tid: String = str((entry as Dictionary).get("id", "")) if entry is Dictionary else str(entry)
			if tid != "":
				var tt: Variant = by_id.get(tid)
				if tt is Dictionary:
					var twt: Variant = (tt as Dictionary).get("tags")
					if twt is Dictionary and not (twt as Dictionary).is_empty():
						out.append(twt)
	var path_v: Variant = nt.get("path")
	if path_v is Array:
		for raw_p in path_v as Array:
			var ps: String = str(raw_p).strip_edges()
			if ps != "":
				var tp: Variant = by_id.get(ps)
				if tp is Dictionary:
					var twp: Variant = (tp as Dictionary).get("tags")
					if twp is Dictionary and not (twp as Dictionary).is_empty():
						out.append(twp)
	elif path_v is String:
		var ps2: String = (path_v as String).strip_edges()
		if ps2 != "":
			var tp2: Variant = by_id.get(ps2)
			if tp2 is Dictionary:
				var twp2: Variant = (tp2 as Dictionary).get("tags")
				if twp2 is Dictionary and not (twp2 as Dictionary).is_empty():
					out.append(twp2)
	var ls_v: Variant = nt.get("lifestyle")
	if ls_v != null:
		var ls: String = str(ls_v)
		if ls != "":
			var tl: Variant = by_id.get(ls)
			if tl is Dictionary:
				var twl: Variant = (tl as Dictionary).get("tags")
				if twl is Dictionary and not (twl as Dictionary).is_empty():
					out.append(twl)
	var hv: Variant = nt.get("health")
	if hv is Array:
		for raw_h in hv as Array:
			var hs: String = str(raw_h).strip_edges()
			if hs != "":
				var th: Variant = by_id.get(hs)
				if th is Dictionary:
					var twh: Variant = (th as Dictionary).get("tags")
					if twh is Dictionary and not (twh as Dictionary).is_empty():
						out.append(twh)
	elif hv is String:
		var hs2: String = (hv as String).strip_edges()
		if hs2 != "":
			var th2: Variant = by_id.get(hs2)
			if th2 is Dictionary:
				var twh2: Variant = (th2 as Dictionary).get("tags")
				if twh2 is Dictionary and not (twh2 as Dictionary).is_empty():
					out.append(twh2)
	var cop: Variant = nt.get("coping")
	if cop is Dictionary:
		var cid: String = str((cop as Dictionary).get("id", ""))
		if cid != "":
			var tcop: Variant = by_id.get(cid)
			if tcop is Dictionary:
				var twcop: Variant = (tcop as Dictionary).get("tags")
				if twcop is Dictionary and not (twcop as Dictionary).is_empty():
					out.append(twcop)
	elif cop is String and (cop as String) != "":
		var tcop2: Variant = by_id.get(cop as String)
		if tcop2 is Dictionary:
			var twcop2: Variant = (tcop2 as Dictionary).get("tags")
			if twcop2 is Dictionary and not (twcop2 as Dictionary).is_empty():
				out.append(twcop2)
	return out


## F2's pick among [param choices] ([{base, tags}]) for [param person], keyed on ("choice", game_seed, event id,
## person id, season): weighted selection via [method RngUtils.weighted_index]; falls back to base weights when
## every trait-adjusted weight is 0. Returns its index (or -1 if [param choices] is empty).
static func pick_choice(gd: GameData, person: Dictionary, choices: Array, event_id: String, season: int, game_seed: int = 0) -> int:
	var n: int = choices.size()
	if n == 0:
		return -1
	var cat: Dictionary = catalogue(gd)
	var c_cfg: Dictionary = cat.file.get("choice", {})
	var m_lo: float = float(c_cfg.get("m_lo", 0.1))
	var m_hi: float = float(c_cfg.get("m_hi", 5.0))
	var tag_dicts: Array = _collect_tag_dicts(cat.by_id as Dictionary, person)
	var w: Array = []
	w.resize(n)
	for i in n:
		var ch: Dictionary = choices[i] as Dictionary
		var base_v: float = float(ch.get("base", 1.0))
		var tags_v: Variant = ch.get("tags")
		var m: float = 1.0
		var blocked: bool = false
		if tags_v is Array and not (tags_v as Array).is_empty() and not tag_dicts.is_empty():
			var tags_arr: Array = tags_v as Array
			for td_raw in tag_dicts:
				var tw: Dictionary = td_raw as Dictionary
				for g in tags_arr:
					var gs: String = g if g is String else str(g)
					var wv: Variant = tw.get(gs)
					if wv != null:
						var wf: float = float(wv)
						if wf <= 0.0:
							blocked = true
							break
						m *= wf
				if blocked:
					break
		w[i] = 0.0 if blocked else (base_v * clampf(m, m_lo, m_hi))
	var r: RandomNumberGenerator = RngUtils.keyed_rng("choice:%d:%s:%s:%d" % [game_seed, event_id, str(person.get("id", "")), season])
	var idx: int = RngUtils.weighted_index(r, w)
	if idx >= 0:
		return idx
	var base_w: Array = []
	base_w.resize(n)
	for i in n:
		base_w[i] = float((choices[i] as Dictionary).get("base", 1.0))
	idx = RngUtils.weighted_index(r, base_w)
	return idx if idx >= 0 else 0


## F3's v2 likes/dislikes term lk(a -> b): for each v2 trait held by [param a], +opinion.like (5) per liked target
## held by [param b] (all 10 kinds; talent matches at any tier) and -opinion.dislike (10) per disliked target.
static func opinion_lk(gd: GameData, a: Dictionary, b: Dictionary) -> float:
	var cat := catalogue(gd)
	var c: Dictionary = cat.file.get("opinion", {})
	var like_v: float = float(c.get("like", 5))
	var dislike_v: float = float(c.get("dislike", 10))
	var va: Array = held_v2(a)
	if va.is_empty():
		return 0.0
	var b_set := {}
	for bid in held(b):
		b_set[str(bid)] = true
	if b_set.is_empty():
		return 0.0
	var lk: float = 0.0
	for vid in va:
		var vt: Dictionary = cat.by_id.get(str(vid), {})
		for target in vt.get("likes", []):
			var tid: String = str(cat.by_name.get(str(target).strip_edges().to_lower(), str(target)))
			if b_set.has(tid):
				lk += like_v
		for target in vt.get("dislikes", []):
			var tid: String = str(cat.by_name.get(str(target).strip_edges().to_lower(), str(target)))
			if b_set.has(tid):
				lk -= dislike_v
	return lk


## F3: person [param a]'s opinion of person [param b] (records), −100 to 100: s per shared personality trait or calling,
## −o per opposed pair (personality sets and gained opposites only), b's bias_all, a's directed regard toward b,
## v2 likes/dislikes lk(a, b), ties, sect term, and targeted gained trait naming b. Computed, never stored.
static func opinion(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> float:
	var cat := catalogue(gd)
	var c: Dictionary = cat.file.get("opinion", {})
	var ta: Dictionary = a.get("npc_traits", {})
	var tb: Dictionary = b.get("npc_traits", {})
	var pa: Array = ta.get("personality", [])
	var pb: Array = tb.get("personality", [])
	var n_sh: int = pa.filter(func(x): return pb.has(x)).size()
	if str(ta.get("calling", "")) != "" and str(ta.get("calling", "")) == str(tb.get("calling", "")):
		n_sh += 1
	var n_op: int = 0
	for x in pa:
		for y in pb:
			if _personality_opposed(cat, str(x), str(y)):
				n_op += 1
	var ga: Array = Array(ta.get("gained", [])).map(func(e): return str(e.get("id", "")))
	var gb: Array = Array(tb.get("gained", [])).map(func(e): return str(e.get("id", "")))
	for x in ga:
		for y in gb:
			if str(cat.by_id.get(x, {}).get("opposed", "")) == y:
				n_op += 1
	var op: float = float(c.get("s", 10)) * n_sh - float(c.get("o", 10)) * n_op
	op += opinion_lk(gd, a, b)
	var sa: Dictionary = db.get_record("sects", str(a.get("sect_id", ""))) if db != null else {}
	var sb: Dictionary = db.get_record("sects", str(b.get("sect_id", ""))) if db != null else {}
	var al_a: String = str(sa.get("alignment", ""))
	var al_b: String = str(sb.get("alignment", ""))
	var opposite: bool = (al_a == "chinh" and al_b == "ma") or (al_a == "ma" and al_b == "chinh")
	var rival: bool = not sa.is_empty() and not sb.is_empty() and ["feud", "war"].has(str(sa.get("relation", {}).get(str(sb.id), "")))
	for id in held(b):
		var rg: Dictionary = cat.by_id.get(str(id), {}).get("regard", {})
		op += float(rg.get("bias_all", 0.0))
		if rg.has("bias_dir") and str(rg.get("toward", "")).contains("righteous") and al_a == "chinh":
			op += float(rg.bias_dir)
	for id in held(a):
		var rg: Dictionary = cat.by_id.get(str(id), {}).get("regard", {})
		if not rg.has("bias_dir"):
			continue
		var tw: String = str(rg.get("toward", ""))
		if (tw.contains("rival") and rival) or (tw.contains("opposite") and opposite):
			op += float(rg.bias_dir)
	var tie: Dictionary = c.get("tie", {})
	var target: float = 0.0
	for e in ta.get("gained", []):
		if str(e.get("target", "")) != "" and str(e.target) == str(b.get("id", "?")):
			target += float(cat.by_id.get(str(e.id), {}).get("regard", {}).get("target", 0.0))
	if db != null and Ties.enabled(gd) and str(a.get("id", "")) != "" and str(b.get("id", "")) != "":
		var season: int = Ties.now(db)
		var tv: float = Ties.tie_value(gd, db, str(a.id), str(b.id), season)
		var en: float = Ties.enmity_value(gd, db, str(a.id), str(b.id), season)
		if target < 0.0:
			op += tv - en + minf(target, en)
		else:
			op += tv + target
		target = 0.0
	elif str(a.get("master_id", "")) == str(b.get("id", "?")) or str(b.get("master_id", "")) == str(a.get("id", "?")):
		op += float(tie.get("master", 30))
	if not sb.is_empty() and str(sb.get("leader_id", "")) == str(b.get("id", "?")) and str(a.get("sect_id", "")) == str(sb.id):
		op += float(tie.get("own_head", 15))
	if not sa.is_empty() and str(sa.id) == str(sb.get("id", "?")):
		op += float(c.get("sect_same", 10))
	elif not sa.is_empty() and not sb.is_empty() and not bool(a.get("is_player", false)) and not bool(b.get("is_player", false)):
		op += float(c.get("sect_k", 0.2)) * float(sa.get("attitude", {}).get(str(sb.id), 0.0))
	op += target
	return clampf(op, -100.0, 100.0)


## F3: the first meeting of [param npc] with the player sets its attitude to att0, once ("met_player"). A record that
## already carries an attitude or a past talk (an older save, an event before any talk) counts as met and keeps it.
static func first_meeting(gd: GameData, db: WorldDB, npc: Dictionary, player: Dictionary, standing: float, hostile_threshold: int) -> void:
	if bool(npc.get("met_player", false)) or not gd.registry.has_file(FILE):
		return
	npc["met_player"] = true
	if int(npc.get("attitude", 0)) != 0 or int(npc.get("last_talk_season", -1)) >= 0:
		return
	npc["attitude"] = att0(gd, db, npc, player, standing, hostile_threshold)


## F3's att0: an NPC's starting attitude to the player at their first meeting, from the NPC's opinion of the player and
## the player's standing with the NPC's sect; clamped to [hostile_threshold + 1, att0_max].
static func att0(gd: GameData, db: WorldDB, npc: Dictionary, player: Dictionary, standing: float, hostile_threshold: int) -> int:
	var c: Dictionary = gd.file(FILE).get("opinion", {})
	var v: float = roundf(opinion(gd, db, npc, player) + float(c.get("k_st", 0.25)) * standing)
	return clampi(int(v), hostile_threshold + 1, int(c.get("att0_max", 30)))


## Returns true when catalogue trait [param trait_id] carries any stat modifier touching artifact slot capacity
## (`artifact_slots`, `single_artifact`, `than_thuc_pct`, `than_thuc`, `than_hon`), used to trigger targeted
## lazy Natal pause/resume sync (`npc-builds.md` Rule 6b, S9).
static func trait_touches_artifact_slots(gd: GameData, trait_id: String) -> bool:
	if gd == null or trait_id == "" or not gd.registry.has_file(FILE):
		return false
	return (catalogue(gd).slot_traits as Dictionary).has(trait_id)


static func _maybe_sync_natal(gd: GameData, db: WorldDB, person: Dictionary, trait_ids: Array, now: int) -> void:
	if db == null or gd == null or bool(person.get("is_player", false)) or bool(person.get("is_beast", false)):
		return
	if int(person.get("realm_index", 0)) < 2 or str(person.get("natal_item_id", "")) == "":
		return
	var pid: String = str(person.get("id", ""))
	if pid == "":
		return
	for tid in trait_ids:
		if trait_touches_artifact_slots(gd, str(tid)):
			BuildGenerator.sync_natal_pause(db, gd, null, pid, now)
			return


## Rules 11-13 and F6: grants (or refreshes) gained trait [param id] to [param person] in season [param now], expiring
## fade_seasons later. Returns "granted", "refreshed", "replaced" or "refused". When [param db] is provided and the
## trait shift touches artifact slots on a CF+ NPC with a Natal artifact, triggers `BuildGenerator.sync_natal_pause`.
static func grant(gd: GameData, person: Dictionary, id: String, now: int, target: String = "", db: WorldDB = null) -> String:
	var cat := catalogue(gd)
	var t: Dictionary = cat.by_id.get(id, {})
	if t.is_empty() or str(cat.kind.get(id, "")) != "gained":
		return "refused"
	var fade_s: int = int(cat.file.get("fade_seasons", 40))
	var nt: Dictionary = _ensure_record(person)
	var g: Array = nt.get("gained", [])
	var rank := func(x: String) -> int: return 1 if str(cat.by_id.get(x, {}).get("grade", "small")) == "notable" else 0
	for e in g:
		if str(e.id) == id:
			e["expires"] = now + fade_s
			return "refreshed"
	for i in g.size():
		var e: Dictionary = g[i]
		if str(e.id) == str(t.get("opposed", "")) or str(cat.by_id.get(str(e.id), {}).get("opposed", "")) == id:
			if int(rank.call(id)) >= int(rank.call(str(e.id))):
				var old_id: String = str(e.id)
				g[i] = {"id": id, "expires": now + fade_s, "target": target}
				nt["gained"] = g
				_maybe_sync_natal(gd, db, person, [id, old_id], now)
				return "replaced"
			return "refused"
	if g.size() < 2:
		g.append({"id": id, "expires": now + fade_s, "target": target})
		nt["gained"] = g
		_maybe_sync_natal(gd, db, person, [id], now)
		return "granted"
	var oldest: int = -1
	for i in g.size():
		if int(rank.call(str(g[i].id))) <= int(rank.call(id)) and (oldest < 0 or int(g[i].expires) < int(g[oldest].expires)):
			oldest = i
	if oldest < 0:
		return "refused"
	var evicted_id: String = str(g[oldest].id)
	g[oldest] = {"id": id, "expires": now + fade_s, "target": target}
	nt["gained"] = g
	_maybe_sync_natal(gd, db, person, [id, evicted_id], now)
	return "replaced"


## Rule 2a, 11a & F6b: grants or refreshes a v2 event-grantable trait (path, lifestyle, health, coping) to
## [param person] at season [param now]. Upbringing and talent are refused for events.
## Returns "granted", "refreshed", "replaced" or "refused". When [param db] is provided and the trait shift
## touches artifact slots on a CF+ NPC with a Natal artifact, triggers `BuildGenerator.sync_natal_pause`.
static func grant_v2(gd: GameData, person: Dictionary, id: String, now: int = 0, db: WorldDB = null) -> String:
	var cat := catalogue(gd)
	var k: String = str(cat.kind.get(id, ""))
	if k == "" or not (k in ["path", "lifestyle", "health", "coping"]):
		return "refused"
	var nt: Dictionary = _ensure_record(person)
	match k:
		"path":
			var paths: Array = _norm_str_array(nt.get("path", []))
			if paths.has(id):
				nt["path"] = paths
				return "refreshed"
			for i in paths.size():
				if _is_opposed(cat, id, str(paths[i])):
					var old_p: String = str(paths[i])
					paths[i] = id
					nt["path"] = paths
					_maybe_sync_natal(gd, db, person, [id, old_p], now)
					return "replaced"
			if paths.size() < 2:
				paths.append(id)
				nt["path"] = paths
				_maybe_sync_natal(gd, db, person, [id], now)
				return "granted"
			return "refused"
		"lifestyle":
			var cur: String = str(nt.get("lifestyle", ""))
			if cur == id:
				return "refreshed"
			nt["lifestyle"] = id
			_maybe_sync_natal(gd, db, person, [id, cur], now)
			return "granted" if cur == "" else "replaced"
		"health":
			var hs: Array = _norm_str_array(nt.get("health", []))
			if hs.has(id):
				nt["health"] = hs
				return "refreshed"
			if hs.size() < 2:
				hs.append(id)
				nt["health"] = hs
				_maybe_sync_natal(gd, db, person, [id], now)
				return "granted"
			if id == "waning_years":
				var old_h: String = str(hs[0])
				hs.remove_at(0)
				hs.append(id)
				nt["health"] = hs
				_maybe_sync_natal(gd, db, person, [id, old_h], now)
				return "replaced"
			return "refused"
		"coping":
			var rv2: Dictionary = cat.file.get("roll_v2", {})
			var fade_c: int = int(rv2.get("coping_fade_seasons", 20))
			var harden_n: int = int(rv2.get("coping_harden_refreshes", 3))
			var cur: Dictionary = _norm_coping(nt.get("coping", {}), cat, now, fade_c)
			if cur.is_empty():
				nt["coping"] = {"id": id, "expires": now + fade_c, "refreshes": 0, "hardened": false}
				_maybe_sync_natal(gd, db, person, [id], now)
				return "granted"
			if str(cur.id) == id:
				if bool(cur.get("hardened", false)):
					nt["coping"] = cur
					return "refreshed"
				var refs: int = int(cur.get("refreshes", 0)) + 1
				cur["refreshes"] = refs
				if refs >= harden_n:
					cur["hardened"] = true
					cur.erase("expires")
				else:
					cur["expires"] = now + fade_c
				nt["coping"] = cur
				return "refreshed"
			if bool(cur.get("hardened", false)):
				return "refused"
			var old_c: String = str(cur.get("id", ""))
			nt["coping"] = {"id": id, "expires": now + fade_c, "refreshes": 0, "hardened": false}
			_maybe_sync_natal(gd, db, person, [id, old_c], now)
			return "replaced"
	return "refused"


## Creation-time / Self-made helper enforcing Rule 2a talent caps (2 rolled/tier B-C, hard max 3 for tier A) and
## opposition rules (no gift+flaw pair, no family opposed to a held kept fate). Returns "granted" or "refused".
static func add_talent(gd: GameData, person: Dictionary, id: String, tier: int, max_talents: int = 2) -> String:
	var cat := catalogue(gd)
	if str(cat.kind.get(id, "")) != "talent" or tier < 1 or tier > 3:
		return "refused"
	var cap: int = clampi(max_talents, 1, 3)
	var nt: Dictionary = _ensure_record(person)
	var talents: Array = Array(nt.get("talent", []))
	if talents.size() >= cap:
		return "refused"
	for ex in talents:
		var eid: String = str(ex.get("id", "")) if ex is Dictionary else str(ex)
		if eid == id or _is_opposed(cat, id, eid):
			return "refused"
	for hf in nt.get("fate", []):
		if _is_opposed(cat, id, str(hf)):
			return "refused"
	talents.append({"id": id, "tier": tier})
	nt["talent"] = talents
	return "granted"


## Rule 2a & 11a: removes a deed-removable v2 trait (path, lifestyle, health, coping — including hardened coping).
## Upbringing and talent cannot be removed. Returns true when removed. When [param db] is provided and the removed
## trait touches artifact slots on a CF+ NPC with a Natal artifact, triggers `BuildGenerator.sync_natal_pause`.
static func remove_v2(gd: GameData, person: Dictionary, id: String, now: int = 0, db: WorldDB = null) -> bool:
	if not person.has("npc_traits") or not (person.npc_traits is Dictionary):
		return false
	var cat := catalogue(gd)
	var k: String = str(cat.kind.get(id, ""))
	if not (k in ["path", "lifestyle", "health", "coping"]):
		return false
	var nt: Dictionary = person.npc_traits
	var removed: bool = false
	match k:
		"path":
			var paths: Array = _norm_str_array(nt.get("path", []))
			if paths.has(id):
				paths.erase(id)
				nt["path"] = paths
				removed = true
		"lifestyle":
			if str(nt.get("lifestyle", "")) == id:
				nt["lifestyle"] = ""
				removed = true
		"health":
			var hs: Array = _norm_str_array(nt.get("health", []))
			if hs.has(id):
				hs.erase(id)
				nt["health"] = hs
				removed = true
		"coping":
			var cop: Variant = nt.get("coping", {})
			if cop is Dictionary and str((cop as Dictionary).get("id", "")) == id:
				nt["coping"] = {}
				removed = true
			elif cop is String and str(cop) == id:
				nt["coping"] = {}
				removed = true
	if removed:
		_maybe_sync_natal(gd, db, person, [id], now)
	return removed


## The cast's authored gained traits (world-depth; names from the catalogue), granted at season [param now] as rule 12
## grants any gained trait, so they fade like the rest. Unknown names are skipped.
static func grant_authored(gd: GameData, person: Dictionary, names: Array, now: int) -> void:
	var cat := catalogue(gd)
	for n in names:
		var id: String = str(cat.by_name.get(str(n).to_lower(), ""))
		if id != "":
			grant(gd, person, id, now)


## Rule 12 & F6b: removes gained traits and unhardened coping traits of [param person] whose expiry <= [param now].
## When [param gd] and [param db] are provided and any expired trait touches artifact slots on a CF+ NPC with a Natal
## artifact, triggers targeted `BuildGenerator.sync_natal_pause`.
static func fade(person: Dictionary, now: int, gd: GameData = null, db: WorldDB = null) -> void:
	var nt_v: Variant = person.get("npc_traits")
	if not (nt_v is Dictionary):
		return
	var nt: Dictionary = nt_v as Dictionary
	var removed_ids: Array = []
	var gv: Variant = nt.get("gained")
	if gv is Array and not (gv as Array).is_empty():
		var g: Array = gv as Array
		var any_exp: bool = false
		for e in g:
			if int((e as Dictionary).get("expires", 0)) <= now:
				any_exp = true
				break
		if any_exp:
			var kept: Array = []
			for e in g:
				if int((e as Dictionary).get("expires", 0)) > now:
					kept.append(e)
				else:
					var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
					if eid != "":
						removed_ids.append(eid)
			nt["gained"] = kept
	var cop: Variant = nt.get("coping")
	if cop is Dictionary and not (cop as Dictionary).is_empty():
		var cd: Dictionary = cop as Dictionary
		if not bool(cd.get("hardened", false)) and cd.has("expires") and int(cd.expires) <= now:
			var cid: String = str(cd.get("id", ""))
			if cid != "":
				removed_ids.append(cid)
			nt["coping"] = {}
	if not removed_ids.is_empty():
		_maybe_sync_natal(gd, db, person, removed_ids, now)


## F6b: grants or removes Waning years on [param person] as remaining lifespan crosses waning_share * lifespan.
## Fast-paths without allocations when already in the target state. Returns true if changed.
static func update_waning(gd: GameData, person: Dictionary, age: float, lifespan: float) -> bool:
	if lifespan <= 0.0:
		return false
	var cat: Dictionary = catalogue(gd)
	var w_s: float = float(cat.file.get("roll_v2", {}).get("waning_share", 0.10))
	var should_have: bool = (lifespan - age) <= w_s * lifespan + 1e-6
	var nt_v: Variant = person.get("npc_traits")
	var nt: Dictionary = nt_v as Dictionary if nt_v is Dictionary else {}
	var raw_h: Variant = nt.get("health")
	var has_waning: bool = false
	if raw_h is Array:
		if not (raw_h as Array).is_empty():
			has_waning = (raw_h as Array).has("waning_years")
	elif raw_h is String:
		has_waning = (raw_h as String) == "waning_years"
	if should_have == has_waning:
		return false
	if should_have:
		if not (nt_v is Dictionary) or not (raw_h is Array):
			var res: String = grant_v2(gd, person, "waning_years")
			return res == "granted" or res == "replaced"
		if str(cat.kind.get("waning_years", "")) != "health":
			return false
		var hs: Array = raw_h as Array
		if hs.size() >= 2:
			hs.remove_at(0)
		hs.append("waning_years")
		return true
	if nt_v is Dictionary and raw_h is Array:
		(raw_h as Array).erase("waning_years")
		return true
	return remove_v2(gd, person, "waning_years")


## Every v2 trait id a person holds (upbringing, talent family ids, path, lifestyle, health, coping id).
static func held_v2(person: Dictionary) -> Array:
	var t: Dictionary = person.get("npc_traits", {})
	if t.is_empty():
		return []
	var out: Array = []
	var up: String = str(t.get("upbringing", ""))
	if up != "":
		out.append(up)
	for entry in t.get("talent", []):
		var tid: String = str(entry.get("id", "")) if entry is Dictionary else str(entry)
		if tid != "":
			out.append(tid)
	for pid in _norm_str_array(t.get("path", [])):
		out.append(pid)
	var ls: String = str(t.get("lifestyle", ""))
	if ls != "":
		out.append(ls)
	for hid in _norm_str_array(t.get("health", [])):
		out.append(hid)
	var cop: Variant = t.get("coping", {})
	if cop is Dictionary:
		var cid: String = str((cop as Dictionary).get("id", ""))
		if cid != "":
			out.append(cid)
	elif cop is String and str(cop) != "":
		out.append(str(cop))
	return out


## Every trait id a person holds across all 10 kinds (v1 personality, calling, fate, gained + v2 kinds).
static func held(person: Dictionary) -> Array:
	var t: Dictionary = person.get("npc_traits", {})
	if t.is_empty():
		return []
	var out: Array = Array(t.get("personality", [])).duplicate()
	if str(t.get("calling", "")) != "":
		out.append(str(t.calling))
	out.append_array(t.get("fate", []))
	for g in t.get("gained", []):
		var gid: String = str(g.get("id", "")) if g is Dictionary else str(g)
		if gid != "":
			out.append(gid)
	out.append_array(held_v2(person))
	return out


## All stat modifier rows across all 10 trait kinds for [param person], resolving [code]own_top_element[/code]
## against [param linh_can] (rule 7, AC-NT-54). Returns [{source, stat, value, scope}].
static func stat_rows(gd: GameData, person: Dictionary, linh_can: Variant = null) -> Array:
	var nt: Dictionary = person.get("npc_traits", {})
	if nt.is_empty() or not gd.registry.has_file(FILE):
		return []
	var cat := catalogue(gd)
	var out: Array = []
	# Non-talent traits across v1 and v2
	var plain_ids: Array = Array(nt.get("personality", [])).duplicate()
	if str(nt.get("calling", "")) != "":
		plain_ids.append(str(nt.calling))
	plain_ids.append_array(nt.get("fate", []))
	for g in nt.get("gained", []):
		var gid: String = str(g.get("id", "")) if g is Dictionary else str(g)
		if gid != "":
			plain_ids.append(gid)
	if str(nt.get("upbringing", "")) != "":
		plain_ids.append(str(nt.upbringing))
	plain_ids.append_array(_norm_str_array(nt.get("path", [])))
	if str(nt.get("lifestyle", "")) != "":
		plain_ids.append(str(nt.lifestyle))
	plain_ids.append_array(_norm_str_array(nt.get("health", [])))
	var cop: Variant = nt.get("coping", {})
	if cop is Dictionary and str((cop as Dictionary).get("id", "")) != "":
		plain_ids.append(str((cop as Dictionary).id))
	elif cop is String and str(cop) != "":
		plain_ids.append(str(cop))
	for id in plain_ids:
		var sid: String = str(id)
		var t: Dictionary = cat.by_id.get(sid, {})
		if t.is_empty():
			continue
		var k: String = str(cat.kind.get(sid, ""))
		var src: String = "%s: %s" % [str(KIND_LABELS.get(k, "Đặc tính")), str(t.get("name_vi", t.get("name", sid)))]
		var rows: Array = Array(t.get("boon", [])) + Array(t.get("cost", [])) + Array(t.get("rows", []))
		for row in rows:
			_append_resolved_row(out, src, row, linh_can)
	# Talent families: flat talent add + tier rows (F1b)
	for entry in nt.get("talent", []):
		if not (entry is Dictionary):
			continue
		var tid: String = str(entry.get("id", ""))
		var fam: Dictionary = cat.by_id.get(tid, {})
		if fam.is_empty():
			continue
		var tiers: Array = Array(fam.get("tiers", []))
		if tiers.is_empty():
			continue
		var tier: int = clampi(int(entry.get("tier", 1)), 1, tiers.size())
		var idx: int = tier - 1
		var names_vi: Array = Array(fam.get("tier_names_vi", []))
		var tname: String = str(names_vi[idx]) if idx < names_vi.size() else str(fam.get("name_vi", fam.get("name", tid)))
		var src: String = "%s: %s" % [str(KIND_LABELS.talent), tname]
		var td: Dictionary = tiers[idx]
		var t_adds: Dictionary = td.get("talent", {})
		for stat_k in t_adds:
			out.append({"source": src, "stat": str(stat_k), "value": float(t_adds[stat_k]), "scope": []})
		for row in td.get("rows", []):
			_append_resolved_row(out, src, row, linh_can)
	return out


static func _append_resolved_row(out: Array, src: String, row: Dictionary, linh_can: Variant) -> void:
	var raw_scope: Array = Array(row.get("scope", []))
	var scope: Array = []
	for s in raw_scope:
		var ss: String = str(s)
		if ss == "own_top_element":
			var top_el: String = own_top_element(linh_can)
			if top_el == "":
				return   # pure Wind or missing root: omit row (rule 7, AC-NT-54)
			scope.append(top_el)
		else:
			scope.append(ss)
	out.append({"source": src, "stat": str(row.stat), "value": float(row.value), "scope": scope})


static func _apply_plain_pack(pack: Array, sheet: StatSheet, gd: GameData, fast_sum: bool, sums: Dictionary, ucache: Dictionary) -> void:
	var stats: PackedStringArray = pack[0]
	var vals: PackedFloat64Array = pack[1]
	var n: int = stats.size()
	if fast_sum:
		for i in n:
			var st: String = stats[i]
			var u_v: Variant = ucache.get(st)
			var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
			sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
	elif sheet._numeric:
		for i in n:
			sheet.add_mod_num(stats[i], vals[i])
	else:
		for i in n:
			sheet.add_mod("", stats[i], vals[i])


static func _apply_scoped_pack(srows: Array, linh_can: Variant, sheet: StatSheet) -> void:
	for sr in srows:
		var sr_a: Array = sr as Array
		var st: String = sr_a[0]
		var val: float = float(sr_a[1])
		var raw_sc: Array = sr_a[2] as Array
		var sc_out: Array
		if bool(sr_a[3]):
			var top_el: String = own_top_element(linh_can)
			if top_el == "":
				continue   # pure Wind or missing root: omit row (rule 7, AC-NT-54)
			sc_out = []
			for s in raw_sc:
				var ss: String = s as String
				sc_out.append(top_el if ss == "own_top_element" else ss)
		else:
			sc_out = raw_sc
		if sheet._combat_mode:
			sheet._add_scoped_combat(st, val, sc_out)
		else:
			sheet.add_mod("", st, val, "", sc_out)


static func _apply_plain_id_numeric(sid: String, plain_lut: Dictionary, scoped_lut: Dictionary, want_scoped: bool,
		linh_can: Variant, sheet: StatSheet, gd: GameData, fast_sum: bool, sums: Dictionary, ucache: Dictionary) -> void:
	var pk: Variant = plain_lut.get(sid)
	if pk != null:
		_apply_plain_pack(pk as Array, sheet, gd, fast_sum, sums, ucache)
	if want_scoped:
		var spk: Variant = scoped_lut.get(sid)
		if spk != null:
			_apply_scoped_pack(spk as Array, linh_can, sheet)


## Fast numeric-only trait modifier application directly into [param sheet] using per-GameData flat LUTs
## (zero `"%s: %s"` string formatting or temporary row Dictionaries). Handles plain rows on numeric sheets
## and both plain + scoped rows (including `own_top_element` resolution against [param linh_can]) on combat/full sheets.
static func add_mods_numeric(gd: GameData, nt: Dictionary, sheet: StatSheet, linh_can: Variant = null) -> void:
	if nt.is_empty() or sheet == null or gd == null or gd.registry == null or not gd.registry.has_file(FILE):
		return
	var cat: Dictionary = catalogue(gd)
	var plain_lut: Dictionary = cat.plain_lut
	var talent_lut: Dictionary = cat.talent_lut
	var want_scoped: bool = sheet._combat_mode or not sheet._numeric
	var fast_sum: bool = sheet._numeric and sheet._building and not sheet._split_item_sums
	var sums: Dictionary = sheet._num_sums
	var ucache: Dictionary = sheet._units_cache

	if fast_sum and not want_scoped:
		var pers_v: Variant = nt.get("personality")
		if pers_v is Array and not (pers_v as Array).is_empty():
			for raw_id in pers_v as Array:
				var pk: Variant = plain_lut.get(raw_id)
				if pk != null:
					var stats: PackedStringArray = (pk as Array)[0]
					var vals: PackedFloat64Array = (pk as Array)[1]
					for i in stats.size():
						var st: String = stats[i]
						var u_v: Variant = ucache.get(st)
						var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
						sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var cal_v: Variant = nt.get("calling")
		if cal_v != null:
			var pk_c: Variant = plain_lut.get(cal_v)
			if pk_c != null:
				var stats: PackedStringArray = (pk_c as Array)[0]
				var vals: PackedFloat64Array = (pk_c as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var fate_v: Variant = nt.get("fate")
		if fate_v is Array and not (fate_v as Array).is_empty():
			for raw_f in fate_v as Array:
				var pk_f: Variant = plain_lut.get(raw_f)
				if pk_f != null:
					var stats: PackedStringArray = (pk_f as Array)[0]
					var vals: PackedFloat64Array = (pk_f as Array)[1]
					for i in stats.size():
						var st: String = stats[i]
						var u_v: Variant = ucache.get(st)
						var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
						sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var gained_v: Variant = nt.get("gained")
		if gained_v is Array and not (gained_v as Array).is_empty():
			for raw_g in gained_v as Array:
				var gid: Variant = (raw_g as Dictionary).get("id") if raw_g is Dictionary else raw_g
				var pk_g: Variant = plain_lut.get(gid)
				if pk_g != null:
					var stats: PackedStringArray = (pk_g as Array)[0]
					var vals: PackedFloat64Array = (pk_g as Array)[1]
					for i in stats.size():
						var st: String = stats[i]
						var u_v: Variant = ucache.get(st)
						var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
						sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var up_v: Variant = nt.get("upbringing")
		if up_v != null:
			var pk_u: Variant = plain_lut.get(up_v)
			if pk_u != null:
				var stats: PackedStringArray = (pk_u as Array)[0]
				var vals: PackedFloat64Array = (pk_u as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var path_v: Variant = nt.get("path")
		if path_v is Array:
			if not (path_v as Array).is_empty():
				for raw_p in path_v as Array:
					var pk_p: Variant = plain_lut.get(raw_p)
					if pk_p == null and raw_p is String:
						pk_p = plain_lut.get((raw_p as String).strip_edges())
					if pk_p != null:
						var stats: PackedStringArray = (pk_p as Array)[0]
						var vals: PackedFloat64Array = (pk_p as Array)[1]
						for i in stats.size():
							var st: String = stats[i]
							var u_v: Variant = ucache.get(st)
							var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
							sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		elif path_v is String and (path_v as String) != "":
			var pk_p2: Variant = plain_lut.get(path_v)
			if pk_p2 == null:
				pk_p2 = plain_lut.get((path_v as String).strip_edges())
			if pk_p2 != null:
				var stats: PackedStringArray = (pk_p2 as Array)[0]
				var vals: PackedFloat64Array = (pk_p2 as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var ls_v: Variant = nt.get("lifestyle")
		if ls_v != null:
			var pk_l: Variant = plain_lut.get(ls_v)
			if pk_l != null:
				var stats: PackedStringArray = (pk_l as Array)[0]
				var vals: PackedFloat64Array = (pk_l as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var health_v: Variant = nt.get("health")
		if health_v is Array:
			if not (health_v as Array).is_empty():
				for raw_h in health_v as Array:
					var pk_h: Variant = plain_lut.get(raw_h)
					if pk_h == null and raw_h is String:
						pk_h = plain_lut.get((raw_h as String).strip_edges())
					if pk_h != null:
						var stats: PackedStringArray = (pk_h as Array)[0]
						var vals: PackedFloat64Array = (pk_h as Array)[1]
						for i in stats.size():
							var st: String = stats[i]
							var u_v: Variant = ucache.get(st)
							var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
							sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		elif health_v is String and (health_v as String) != "":
			var pk_h2: Variant = plain_lut.get(health_v)
			if pk_h2 == null:
				pk_h2 = plain_lut.get((health_v as String).strip_edges())
			if pk_h2 != null:
				var stats: PackedStringArray = (pk_h2 as Array)[0]
				var vals: PackedFloat64Array = (pk_h2 as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var cop_v: Variant = nt.get("coping")
		if cop_v is Dictionary:
			if not (cop_v as Dictionary).is_empty():
				var pk_cop: Variant = plain_lut.get((cop_v as Dictionary).get("id"))
				if pk_cop != null:
					var stats: PackedStringArray = (pk_cop as Array)[0]
					var vals: PackedFloat64Array = (pk_cop as Array)[1]
					for i in stats.size():
						var st: String = stats[i]
						var u_v: Variant = ucache.get(st)
						var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
						sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		elif cop_v is String and (cop_v as String) != "":
			var pk_cop2: Variant = plain_lut.get(cop_v)
			if pk_cop2 != null:
				var stats: PackedStringArray = (pk_cop2 as Array)[0]
				var vals: PackedFloat64Array = (pk_cop2 as Array)[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		var tal_v: Variant = nt.get("talent")
		if tal_v is Array and not (tal_v as Array).is_empty():
			for entry in tal_v as Array:
				if not (entry is Dictionary):
					continue
				var ed: Dictionary = entry as Dictionary
				var tiers_v: Variant = talent_lut.get(ed.get("id"))
				if tiers_v == null:
					continue
				var tiers_lut: Array = tiers_v as Array
				var t_pack: Array = tiers_lut[clampi(int(ed.get("tier", 1)), 1, tiers_lut.size()) - 1] as Array
				var stats: PackedStringArray = t_pack[0]
				var vals: PackedFloat64Array = t_pack[1]
				for i in stats.size():
					var st: String = stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(vals[i] * u + 1e-6))
		return

	var scoped_lut: Dictionary = cat.scoped_lut
	var pers_v2: Variant = nt.get("personality")
	if pers_v2 is Array:
		for raw_id in pers_v2 as Array:
			var sid: String = raw_id if raw_id is String else str(raw_id)
			if sid != "":
				_apply_plain_id_numeric(sid, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var cal_v2: Variant = nt.get("calling")
	if cal_v2 != null:
		var cal: String = cal_v2 if cal_v2 is String else str(cal_v2)
		if cal != "":
			_apply_plain_id_numeric(cal, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var fate_v2: Variant = nt.get("fate")
	if fate_v2 is Array:
		for raw_f in fate_v2 as Array:
			var fid: String = raw_f if raw_f is String else str(raw_f)
			if fid != "":
				_apply_plain_id_numeric(fid, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var gained_v2: Variant = nt.get("gained")
	if gained_v2 is Array:
		for raw_g in gained_v2 as Array:
			var gid: String = str((raw_g as Dictionary).get("id", "")) if raw_g is Dictionary else (raw_g if raw_g is String else str(raw_g))
			if gid != "":
				_apply_plain_id_numeric(gid, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var up_v2: Variant = nt.get("upbringing")
	if up_v2 != null:
		var up: String = up_v2 if up_v2 is String else str(up_v2)
		if up != "":
			_apply_plain_id_numeric(up, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var path_v2: Variant = nt.get("path")
	if path_v2 is Array:
		for raw_p in path_v2 as Array:
			var ps: String = raw_p if raw_p is String else str(raw_p)
			if ps != "":
				if not plain_lut.has(ps) and (not want_scoped or not scoped_lut.has(ps)):
					ps = ps.strip_edges()
				if ps != "":
					_apply_plain_id_numeric(ps, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)
	elif path_v2 is String:
		var ps2: String = path_v2 as String
		if ps2 != "":
			if not plain_lut.has(ps2) and (not want_scoped or not scoped_lut.has(ps2)):
				ps2 = ps2.strip_edges()
			if ps2 != "":
				_apply_plain_id_numeric(ps2, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var ls_v2: Variant = nt.get("lifestyle")
	if ls_v2 != null:
		var ls: String = ls_v2 if ls_v2 is String else str(ls_v2)
		if ls != "":
			_apply_plain_id_numeric(ls, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var health_v2: Variant = nt.get("health")
	if health_v2 is Array:
		for raw_h in health_v2 as Array:
			var hs: String = raw_h if raw_h is String else str(raw_h)
			if hs != "":
				if not plain_lut.has(hs) and (not want_scoped or not scoped_lut.has(hs)):
					hs = hs.strip_edges()
				if hs != "":
					_apply_plain_id_numeric(hs, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)
	elif health_v2 is String:
		var hs2: String = health_v2 as String
		if hs2 != "":
			if not plain_lut.has(hs2) and (not want_scoped or not scoped_lut.has(hs2)):
				hs2 = hs2.strip_edges()
			if hs2 != "":
				_apply_plain_id_numeric(hs2, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var cop_v2: Variant = nt.get("coping")
	if cop_v2 is Dictionary:
		var cid_v: Variant = (cop_v2 as Dictionary).get("id")
		if cid_v != null:
			var cid: String = cid_v if cid_v is String else str(cid_v)
			if cid != "":
				_apply_plain_id_numeric(cid, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)
	elif cop_v2 is String:
		var cid2: String = cop_v2 as String
		if cid2 != "":
			_apply_plain_id_numeric(cid2, plain_lut, scoped_lut, want_scoped, linh_can, sheet, gd, fast_sum, sums, ucache)

	var tal_v2: Variant = nt.get("talent")
	if tal_v2 is Array:
		for entry in tal_v2 as Array:
			if not (entry is Dictionary):
				continue
			var ed: Dictionary = entry as Dictionary
			var tid_v: Variant = ed.get("id")
			if tid_v == null:
				continue
			var tid: String = tid_v if tid_v is String else str(tid_v)
			var tiers_v: Variant = talent_lut.get(tid)
			if tiers_v == null:
				continue
			var tiers_lut: Array = tiers_v as Array
			var tier_idx: int = clampi(int(ed.get("tier", 1)), 1, tiers_lut.size()) - 1
			var t_pack: Array = tiers_lut[tier_idx] as Array
			if not (t_pack[0] as PackedStringArray).is_empty():
				_apply_plain_pack(t_pack, sheet, gd, fast_sum, sums, ucache)
			if want_scoped:
				var ts_rows: Array = t_pack[2] as Array
				if not ts_rows.is_empty():
					_apply_scoped_pack(ts_rows, linh_can, sheet)


## Talent-tier sources affecting [param talent_id] (e.g. "ngo_tinh") for [param person], for Breakdown and grade
## display (F1b, AC-NT-39). Returns [{id, tier, name, name_vi, value}].
static func talent_tier_sources(gd: GameData, person: Dictionary, talent_id: String) -> Array:
	var nt: Dictionary = person.get("npc_traits", {})
	if nt.is_empty() or not gd.registry.has_file(FILE):
		return []
	var cat := catalogue(gd)
	var out: Array = []
	for entry in nt.get("talent", []):
		if not (entry is Dictionary):
			continue
		var tid: String = str(entry.get("id", ""))
		var fam: Dictionary = cat.by_id.get(tid, {})
		if fam.is_empty() or str(fam.get("stat", "")) != talent_id:
			continue
		var tiers: Array = Array(fam.get("tiers", []))
		if tiers.is_empty():
			continue
		var tier: int = clampi(int(entry.get("tier", 1)), 1, tiers.size())
		var idx: int = tier - 1
		var names: Array = Array(fam.get("tier_names", []))
		var names_vi: Array = Array(fam.get("tier_names_vi", []))
		var val: float = float(Dictionary(tiers[idx].get("talent", {})).get(talent_id, 0.0))
		out.append({
			"id": tid,
			"tier": tier,
			"name": str(names[idx]) if idx < names.size() else tid,
			"name_vi": str(names_vi[idx]) if idx < names_vi.size() else tid,
			"value": val,
		})
	return out


## Rule 8a: union of all [code]opens[/code] hook ids from every trait [param person] holds (computed, never stored).
static func opened_hooks(gd: GameData, person: Dictionary) -> Array:
	var cat := catalogue(gd)
	var seen := {}
	var out: Array = []
	for id in held(person):
		var t: Dictionary = cat.by_id.get(str(id), {})
		for h in t.get("opens", []):
			var hs: String = str(h)
			if hs != "" and not seen.has(hs):
				seen[hs] = true
				out.append(hs)
	return out


## Rule 8a & AC-NT-47: dialogue verb ids available when [param player] speaks with [param npc], filtered to
## [param verb_defs] (consumer records [{id, side}]; defaults to catalogue verb_hooks when omitted / null).
## Hooks with no entry in [param verb_defs] add nothing.
static func available_verbs(gd: GameData, player: Dictionary, npc: Dictionary, verb_defs: Variant = null) -> Array:
	var cat := catalogue(gd)
	var defs: Array = Array(cat.verb_hooks) if verb_defs == null else Array(verb_defs)
	if defs.is_empty():
		return []
	var p_hooks := {}
	for h in opened_hooks(gd, player):
		p_hooks[str(h)] = true
	var n_hooks := {}
	for h in opened_hooks(gd, npc):
		n_hooks[str(h)] = true
	var out: Array = []
	for vd in defs:
		if not (vd is Dictionary):
			continue
		var vid: String = str(vd.get("id", ""))
		if vid == "":
			continue
		var hook: String = vid if vid.begins_with("verb:") else ("verb:" + vid)
		var side: String = str(vd.get("side", ""))
		if side == "":
			side = str(cat.verb_side.get(vid, "self"))
		var ok: bool = false
		match side:
			"self":
				ok = p_hooks.has(hook)
			"other":
				ok = n_hooks.has(hook)
			"either":
				ok = p_hooks.has(hook) or n_hooks.has(hook)
		if ok and not out.has(vid):
			out.append(vid)
	return out


## Validates a traits catalogue dictionary against Rules 5, 7a, 8a, AC-NT-38 and AC-NT-48. Returns an array of error
## strings (empty when valid). Uses [param gd]'s loaded traits file when [param raw] is null.
static func validate_catalogue(gd: GameData, raw: Variant = null) -> Array:
	var f: Dictionary = gd.file(FILE) if raw == null else (raw as Dictionary)
	var errors: Array = []
	var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
	var cm: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {})
	var valid_stats := {}
	for k in labels:
		valid_stats[str(k)] = true
	for k in cm.get("passive", {}):
		valid_stats[str(k)] = true
	for k in cm.get("static", []):
		valid_stats[str(k)] = true
	for k in cm.get("out_of_fight", []):
		valid_stats[str(k)] = true
	var by_name := {}
	for k in ALL_KINDS:
		for t in f.get(k, []):
			var tid: String = str(t.get("id", ""))
			by_name[tid.to_lower()] = tid
			var nm: String = str(t.get("name", "")).to_lower()
			if nm != "":
				by_name[nm] = tid
	var tier_adds: Array = Array(f.get("roll_v2", {}).get("talent_tier_add", [6, 12, 20]))
	for k in KINDS_V2:
		for t in f.get(k, []):
			var tid: String = str(t.get("id", "?"))
			var all_rows: Array = []
			if k == "talent":
				var tiers: Array = Array(t.get("tiers", []))
				var dir: int = int(t.get("direction", 1))
				var tstat: String = str(t.get("stat", ""))
				if tiers.size() != 3:
					errors.append("%s: talent family must have 3 tiers (got %d)" % [tid, tiers.size()])
				for i in tiers.size():
					var td: Dictionary = tiers[i]
					var tmap: Dictionary = td.get("talent", {})
					var want: float = float(dir * int(tier_adds[i])) if i < tier_adds.size() else 0.0
					if not tmap.has(tstat) or not is_equal_approx(float(tmap[tstat]), want):
						errors.append("%s tier %d: expected %s %g" % [tid, i + 1, tstat, want])
					all_rows.append_array(Array(td.get("rows", [])))
			else:
				all_rows = Array(t.get("rows", []))
			for r in all_rows:
				if not (r is Dictionary):
					errors.append("%s: non-dict row" % tid)
					continue
				for rk in r:
					if not (str(rk) in ["stat", "value", "scope"]):
						errors.append("%s: rule 7a illegal row field %s" % [tid, str(rk)])
				var st: String = str(r.get("stat", ""))
				if st.ends_with("_more") or st == "damage_more":
					errors.append("%s: rule 5 more row %s forbidden" % [tid, st])
				elif not valid_stats.has(st):
					errors.append("%s: unknown or Pending stat key %s" % [tid, st])
				for sc in r.get("scope", []):
					var scs: String = str(sc).to_lower()
					if _ENV_SCOPES.has(scs):
						errors.append("%s: rule 7a environment scope %s forbidden" % [tid, str(sc)])
			for h in t.get("opens", []):
				var hs: String = str(h)
				var ok_h: bool = false
				for pref in _HOOK_PREFIXES:
					if hs.begins_with(pref):
						ok_h = true
						break
				if not ok_h:
					errors.append("%s: invalid hook prefix %s" % [tid, hs])
			for lk in Array(t.get("likes", [])) + Array(t.get("dislikes", [])):
				if not by_name.has(str(lk).strip_edges().to_lower()):
					errors.append("%s: unknown like/dislike target %s" % [tid, str(lk)])
	return errors


## Sects F15: a person's summed pulls across all held traits plus any opened [code]policy:*[/code] hooks (rule 8a).
static func pulls(gd: GameData, person: Dictionary) -> Dictionary:
	var cat := catalogue(gd)
	var out := {"dials": {}, "dial_when_thriving": {}, "war_odds": INF, "rebel_odds": INF, "weariness": 0.0, "weariness_truce": 0.0,
		"half_loss_weariness": false, "loyalty": 0.0,
		"pact_line": INF, "alignment_factor": 1.0, "attitude_speed": {"hostile": 1.0, "friendly": 1.0}, "bias_from_all": 0.0,
		"bold": false, "never_bold": false, "needs_halved": false, "fickle": false, "first_track": "", "abs_sum": 0.0,
		"bias_dir": {"rivals": 0.0, "opposite": 0.0, "from_righteous": 0.0}}
	for id in held(person):
		var t: Dictionary = cat.by_id.get(str(id), {})
		if t.is_empty():
			continue
		var rg: Dictionary = t.get("regard", {})
		if rg.has("bias_dir"):
			var tw: String = str(rg.get("toward", ""))
			var slot: String = "rivals" if tw.contains("rival") else ("opposite" if tw.contains("opposite") else ("from_righteous" if tw.contains("righteous") else ""))
			if slot != "":
				out.bias_dir[slot] = float(out.bias_dir[slot]) + float(rg.bias_dir)
		_apply_pull(out, t.get("pulls", {}))
	for hook in opened_hooks(gd, person):
		if cat.policy_hooks.has(hook):
			_apply_pull(out, cat.policy_hooks[hook])
	if float(out.war_odds) == INF:
		out.erase("war_odds")
	if float(out.rebel_odds) == INF:
		out.erase("rebel_odds")
	return out


static func _apply_pull(out: Dictionary, p: Dictionary) -> void:
	if p.is_empty():
		return
	for d in p.get("dials", {}):
		out.dials[d] = float(out.dials.get(d, 0.0)) + float(p.dials[d])
		out.abs_sum = float(out.abs_sum) + absf(float(p.dials[d]))
	for d in p.get("dial_when_thriving", {}):
		out.dial_when_thriving[d] = float(out.dial_when_thriving.get(d, 0.0)) + float(p.dial_when_thriving[d])
	if p.has("war_odds"):
		out.war_odds = minf(float(out.war_odds), float(p.war_odds))
	if p.has("rebel_odds"):
		out.rebel_odds = minf(float(out.rebel_odds), float(p.rebel_odds))
	if bool(p.get("weariness_for_truce", false)):
		out.weariness_truce = float(out.weariness_truce) + float(p.get("weariness", 0.0))
	else:
		out.weariness = float(out.weariness) + float(p.get("weariness", 0.0))
	if bool(p.get("half_loss_weariness", false)):
		out.half_loss_weariness = true
	out.loyalty = float(out.loyalty) + float(p.get("loyalty", 0.0))
	if p.has("pact_line") and str(p.get("pact_line_scope", "")) == "":
		out.pact_line = minf(float(out.pact_line), float(p.pact_line))
	out.alignment_factor = float(out.alignment_factor) * float(p.get("alignment_factor", 1.0))
	if p.has("attitude_speed"):
		out.attitude_speed[str(p.get("attitude_speed_when", "hostile"))] = float(p.attitude_speed)
	out.bias_from_all = float(out.bias_from_all) + float(p.get("attitude_bias_from_all", 0.0))
	for k in ["bold", "never_bold", "needs_halved", "fickle"]:
		if bool(p.get(k, false)):
			out[k] = true
	if p.has("invest_share"):
		out["invest_share"] = float(p.invest_share)
	if p.has("draw_mult"):
		out["draw_mult"] = float(p.draw_mult)
	if str(p.get("first_track", "")) != "" and str(out.first_track) == "":
		out.first_track = str(p.first_track)


## A sect's leader's pulls ({} pulls of nobody when it has no living leader).
static func leader_pulls(gd: GameData, db: WorldDB, sect: Dictionary) -> Dictionary:
	var lead: Dictionary = db.get_record("people", str(sect.get("leader_id", "")))
	if lead.is_empty() or not bool(lead.get("alive", false)):
		return pulls(gd, {})
	return pulls(gd, lead)
