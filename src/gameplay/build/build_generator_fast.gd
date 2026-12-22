class_name BuildGeneratorFast
extends RefCounted
## WeakRef-keyed read-only lookup caches and zero-clone fast paths for [BuildGenerator].
## All caches hold only [WeakRef] pointers to [GameData]/[DaoDoTree] and verify backing
## dictionary identity via [method is_same], so [GameData] is never leaked and mutable
## test fixtures never observe stale entries. Zero private [WorldDB] access.

static var _learn_cfg_cache: Dictionary = {}
static var _skill_cfg_cache: Dictionary = {}
static var _variant_tpl_cache: Dictionary = {}
static var _equip_role_cache: Dictionary = {}
static var _names_cfg_cache: Dictionary = {}
static var _edges_cfg_cache: Dictionary = {}
static var _create_cfg_cache: Dictionary = {}
static var _focus_cache: Dictionary = {}
static var _sect_taught_cache: Dictionary = {}
static var _diag_fast_cache: Dictionary = {}
static var _tree_re_cache: Dictionary = {}
static var _mastery_stub: Character = null
static var _mastery_lc: LinhCan = null

const _GROUP_PRIORITY_HIGH := {
	"vitality_regen": true, "guard_ward": true, "linh_luc_flow": true, "crit_precision": true,
	"art_tempo": true, "penetration": true, "soul_mind": true, "ailment_curse": true,
}
const _GROUP_PRIORITY_ELEM := {
	"fire_offense": true, "water_ice": true, "wood_wind": true, "earth_weight": true, "variant_chaos": true,
}
const _DIAG_CORE_STATS := {"bonus_slots": true, "reserve_eff_pct": true}


## Prunes dead [WeakRef] entries from all fast-path caches.
static func prune_all() -> void:
	for c in [_learn_cfg_cache, _skill_cfg_cache, _variant_tpl_cache, _equip_role_cache, _names_cfg_cache, _edges_cfg_cache, _create_cfg_cache, _focus_cache, _sect_taught_cache, _diag_fast_cache, _tree_re_cache]:
		_prune_cache(c as Dictionary)


static func _prune_cache(cache: Dictionary, limit: int = 64) -> void:
	var dead: Array = []
	for k in cache:
		var v: Variant = cache[k]
		if not (v is Dictionary) or not ((v as Dictionary).get("_wr") is WeakRef) or ((v as Dictionary)["_wr"] as WeakRef).get_ref() == null:
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= limit:
		cache.clear()


static func _hit_gd(cache: Dictionary, gid: int, gd: GameData, ref_key: String, ref_val: Variant) -> Dictionary:
	var hit: Variant = cache.get(gid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("_wr")
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), gd) and is_same(hd.get(ref_key), ref_val):
			return hd
	return {}


## Returns cached read-only technique-learning config for [param gd].
static func learn_cfg(gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.world_gen().npc_builds
	var cp_file: Dictionary = gd.cong_phap_file()
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_learn_cfg_cache, gid, gd, "nb_ref", cfg)
	if not hit.is_empty() and is_same(hit.get("cp_ref"), cp_file):
		return hit
	var body_set: Dictionary = {}
	for ab in cfg.get("aux_body_archetypes", []):
		body_set[str(ab)] = true
	var commons: Array = cp_file.get("commons_tiers", [0]) as Array
	var out := {
		"_wr": weakref(gd), "nb_ref": cfg, "cp_ref": cp_file,
		"tier_max": int(cfg.get("cong_phap_tier_max", 3)),
		"layers_per_realm": int(cfg.get("tech_layers_per_realm", 3)),
		"aux_retries": maxi(0, int(cfg.get("aux_retry_attempts", 3))),
		"tier_per_realm": float(cfg.get("cong_phap_tier_per_realm", 0.0)),
		"aux_by_realm": cfg.get("aux_techniques_by_realm", [0]),
		"aux_body_set": body_set,
		"commons_last_tier": int(commons[-1]) if not commons.is_empty() else 0,
	}
	_prune_cache(_learn_cfg_cache)
	_learn_cfg_cache[gid] = out
	return out


## Returns cached read-only skill-training config for [param gd].
static func skill_cfg(gd: GameData, default_calling_skills: Dictionary) -> Dictionary:
	var cfg: Dictionary = gd.world_gen().npc_builds
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_skill_cfg_cache, gid, gd, "nb_ref", cfg)
	if not hit.is_empty():
		return hit
	var lv_min: int = int(cfg.get("skill_level_min", 1))
	var out := {
		"_wr": weakref(gd), "nb_ref": cfg,
		"arch_skills": cfg.get("archetype_skills", {}),
		"calling_skills": cfg.get("calling_skills", default_calling_skills),
		"jitter_max": maxi(0, int(cfg.get("skill_level_jitter_max", 1))),
		"lv_min": lv_min,
		"lv_max": maxi(lv_min, int(cfg.get("skill_level_max", 9))),
		"base_lv": int(cfg.skill_level_base),
		"per_realm": int(cfg.skill_level_per_realm),
	}
	_prune_cache(_skill_cfg_cache)
	_skill_cfg_cache[gid] = out
	return out


## Returns non-forbidden, NPC-eligible technique templates of [param tech_kind], sorted by tier descending.
## Preserves exact candidate ordering for tie-broken selection in `BuildGenerator.pick_accepted_variant_template`.
static func variant_templates_by_kind(gd: GameData, tech_kind: String, is_forbidden: Callable) -> Array:
	var cp_file: Dictionary = gd.cong_phap_file()
	var fx_ref: Dictionary = gd.file("combat_effects") if (gd.registry != null and gd.registry.has_file("combat_effects")) else {}
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_variant_tpl_cache, gid, gd, "cp_ref", cp_file)
	var by_kind: Dictionary
	if not hit.is_empty() and is_same(hit.get("fx_ref"), fx_ref):
		by_kind = hit["by_kind"] as Dictionary
	else:
		by_kind = {}
		for raw_t in cp_file.get("templates", []):
			if not (raw_t is Dictionary):
				continue
			var t: Dictionary = raw_t as Dictionary
			var tid: String = str(t.get("id", ""))
			if tid == "" or bool(t.get("forbidden", false)) or bool(is_forbidden.call(gd, t)):
				continue
			var raw_names: Variant = t.get("names", null)
			if not (raw_names is Array) or (raw_names as Array).is_empty():
				continue
			var tk: String = str(t.get("tech_kind", ""))
			var names: Array = []
			for nv in raw_names as Array:
				names.append(str(nv))
			var entry := {"id": tid, "tier": int(t.get("tier", 99)), "names": names, "t": t}
			if not by_kind.has(tk):
				by_kind[tk] = []
			(by_kind[tk] as Array).append(entry)
		for tk_k in by_kind:
			(by_kind[tk_k] as Array).sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool:
					var ta: int = int(a["tier"])
					var tb: int = int(b["tier"])
					return ta > tb if ta != tb else str(a["id"]) < str(b["id"])
			)
		_prune_cache(_variant_tpl_cache)
		_variant_tpl_cache[gid] = {"_wr": weakref(gd), "cp_ref": cp_file, "fx_ref": fx_ref, "by_kind": by_kind}
	return by_kind.get(tech_kind, []) as Array


## Returns cached per-`(gd, realm, archetype)` equip metadata and base-id-to-slot-names fit table.
static func equip_role_cfg(gd: GameData, sc: Dictionary, realm_index: int, arch_id: String) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var cfg: Dictionary = sc["nb_ref"] as Dictionary
	var eq_cfg: Dictionary = sc["eq_ref"] as Dictionary
	var hit: Dictionary = _hit_gd(_equip_role_cache, gid, gd, "nb_ref", cfg)
	if hit.is_empty() or not is_same(hit.get("eq_ref"), eq_cfg):
		var slot_roles: Dictionary = sc["slot_roles"] as Dictionary
		var base_names: Array = sc["base_names"] as Array
		var base_slots: Dictionary = sc["base_slots"] as Dictionary
		var base_caps: Dictionary = {}
		for bs in base_names:
			base_caps[bs] = int(base_slots[bs])
		var fit_by_base: Dictionary = {}
		var base_roles_ref: Dictionary = {}
		for raw_b in gd.artifacts_file().get("bases", []):
			if not (raw_b is Dictionary):
				continue
			var bd: Dictionary = raw_b as Dictionary
			var bid: String = str(bd.get("id", ""))
			if bid == "":
				continue
			var r_list: Array = bd.get("roles", []) as Array
			base_roles_ref[bid] = r_list
			var fits: Array = []
			for bslot in base_names:
				var allowed_v: Variant = slot_roles.get(bslot)
				if allowed_v is Array:
					for rv in r_list:
						if (allowed_v as Array).has(rv):
							fits.append(str(bslot))
							break
			fit_by_base[bid] = fits
		hit = {
			"_wr": weakref(gd), "nb_ref": cfg, "eq_ref": eq_cfg,
			"base_caps": base_caps, "base_names": base_names, "slot_roles": slot_roles,
			"fit_by_base": fit_by_base, "base_roles_ref": base_roles_ref,
			"extra_arr": sc["extra_by_realm"] as Array,
			"grade_cap_base": int(cfg.get("artifact_grade_cap_base", 1)),
			"grade_cap_max": int(cfg.get("artifact_grade_cap_max", 4)),
			"artifacts_base": int(cfg.artifacts_base),
			"artifacts_per_realm": int(cfg.artifacts_per_realm),
			"artifacts_max": int(cfg.artifacts_max),
			"root_elem_chance": float(cfg.artifact_root_element_chance),
			"by_rr": {},
		}
		_prune_cache(_equip_role_cache)
		_equip_role_cache[gid] = hit
	var by_rr: Dictionary = hit["by_rr"] as Dictionary
	var rkey: String = "%d|%s" % [realm_index, arch_id]
	var rr_hit: Variant = by_rr.get(rkey)
	if rr_hit is Dictionary:
		return rr_hit as Dictionary
	var extra_arr: Array = hit["extra_arr"] as Array
	var bases: Array = (sc["arch_bases"] as Dictionary).get(arch_id, gd.archetype(arch_id).get("artifact_bases", [])) as Array
	var rr := {
		"bases": bases,
		"grade_cap": mini(int(hit["grade_cap_base"]) + realm_index, int(hit["grade_cap_max"])),
		"count": mini(int(hit["artifacts_base"]) + realm_index * int(hit["artifacts_per_realm"]), int(hit["artifacts_max"])),
		"realm_extra": int(extra_arr[clampi(realm_index, 0, extra_arr.size() - 1)]),
		"root_elem_chance": float(hit["root_elem_chance"]),
		"base_caps": hit["base_caps"] as Dictionary, "base_names": hit["base_names"] as Array,
		"slot_roles": hit["slot_roles"] as Dictionary, "fit_by_base": hit["fit_by_base"] as Dictionary,
		"base_roles_ref": hit["base_roles_ref"] as Dictionary,
	}
	by_rr[rkey] = rr
	return rr


## Returns precomputed fitting base-slot names for [param art], falling back to dynamic role matching if custom.
static func fit_slots_for_art(gd: GameData, eq_meta: Dictionary, art: Dictionary) -> Array:
	var bid_v: Variant = art.get("base", null)
	if bid_v != null:
		var bid: String = bid_v if bid_v is String else str(bid_v)
		var fit_map: Dictionary = eq_meta["fit_by_base"] as Dictionary
		if fit_map.has(bid) and (not art.has("roles") or is_same(art["roles"], (eq_meta["base_roles_ref"] as Dictionary).get(bid))):
			return fit_map[bid] as Array
	var out: Array = []
	var slot_roles: Dictionary = eq_meta["slot_roles"] as Dictionary
	var r_list: Array = art["roles"] as Array if art.has("roles") else gd.artifact_base(str(art.get("base", ""))).get("roles", [])
	for bslot in eq_meta["base_names"] as Array:
		var allowed_v: Variant = slot_roles.get(bslot)
		if allowed_v is Array:
			for rv in r_list:
				if (allowed_v as Array).has(rv):
					out.append(str(bslot))
					break
	return out


## Checks whether any already-fetched item dictionary in [param arts] carries a reserved ward.
## Avoids a redundant second `WorldDB.get_record("items", ...)` loop after base-slot assignment.
static func has_reserved_ward_arts(arts: Dictionary, named_ward: Dictionary, base_ward: Dictionary) -> bool:
	if arts.is_empty() or (named_ward.is_empty() and base_ward.is_empty()):
		return false
	var check_base: bool = not base_ward.is_empty()
	for iid in arts:
		var it: Dictionary = arts[iid] as Dictionary
		var named_v: Variant = it.get("named", null)
		if named_v != null and str(named_v) != "":
			if named_ward.has(str(named_v)):
				return true
			continue
		if check_base and base_ward.has(str(it.get("base", ""))):
			return true
	return false


## Returns [param true] iff any slotted technique layer in [param c] is below its realm cap, and bumps it.
static func advance_all_slotted_to_realm_cap(c: Character, layers_per_realm: int) -> bool:
	var cap_base: int = layers_per_realm * (c.realm_index + 1)
	var seen := {}
	var changed: bool = false
	var slotted: Array = [c.main_tech, c.second_tech]
	slotted.append_array(c.aux_tech)
	for raw_k in slotted:
		var tk: String = str(raw_k)
		if tk == "" or seen.has(tk):
			continue
		seen[tk] = true
		var entry_v: Variant = c.techniques.get(tk)
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var def_v: Variant = entry.get("def")
		var def_layers: int = maxi(1, int((def_v as Dictionary).get("layers", 1))) if def_v is Dictionary else 1
		var target_layer: int = clampi(cap_base, 1, def_layers)
		if int(entry.get("layer", 1)) < target_layer:
			entry["layer"] = target_layer
			changed = true
	return changed


## Allocates Đạo Đồ cluster masteries directly from a people [param rec] without calling
## [method Character.from_dict]. Returns [param true] iff `rec["dao_do_masteries"]` changed.
static func allocate_masteries_rec(
	rec: Dictionary,
	gd: GameData,
	tree: DaoDoTree,
	sc: Dictionary,
	peak_realm: int,
	combat_stats: Dictionary,
	focus_group_map: Dictionary
) -> bool:
	if not bool(sc["mastery_use"]) or tree == null or gd == null:
		return false
	var npc_curve: Array = sc["mastery_curve"] as Array
	var b_curve: Array = sc["mastery_bcurve"] as Array
	if npc_curve.is_empty() or b_curve.is_empty():
		return false
	var npc_cap: int = maxi(0, int(npc_curve[clampi(peak_realm, 0, npc_curve.size() - 1)]))
	var pts_total: int = maxi(0, int(b_curve[clampi(peak_realm, 0, b_curve.size() - 1)])) + maxi(0, int(rec.get("bonus_mastery_points", 0)))
	var cur_raw: Variant = rec.get("dao_do_masteries")
	var cur_d: Dictionary = cur_raw as Dictionary if cur_raw is Dictionary else {}
	var slots_left: int = maxi(0, mini(npc_cap, pts_total) - cur_d.size())
	if slots_left <= 0:
		return false
	if _mastery_stub == null:
		_mastery_stub = Character.new()
		_mastery_lc = LinhCan.new()
		_mastery_stub.linh_can = _mastery_lc
	var stub: Character = _mastery_stub
	stub.id = str(rec.get("id", "")); stub.is_player = false; stub.is_beast = false
	stub.realm_index = int(rec.get("realm_index", 0))
	stub.level_peak = maxi(1, int(rec.get("level_peak", int(rec.get("level", 1)))))
	stub.bonus_mastery_points = maxi(0, int(rec.get("bonus_mastery_points", 0)))
	stub.linh_thach = int(rec.get("linh_thach", 0)); stub.archetype = str(rec.get("archetype", ""))
	stub.tree_nodes = rec["tree_nodes"] as Array if rec.get("tree_nodes") is Array else []
	stub.beasts = rec["beasts"] as Array if rec.get("beasts") is Array else []
	stub.insect_colonies = rec["insect_colonies"] as Array if rec.get("insect_colonies") is Array else []
	stub.dao_do_masteries = cur_d.duplicate()
	var unlocked: Array[int] = DaoDoMastery.unlocked_clusters(stub, tree)
	if unlocked.is_empty():
		return false
	var opened_in_cluster: Dictionary = {}
	var nodes_map: Dictionary = tree.nodes
	for raw_nid in stub.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(raw_nid))
		if nd_v is Dictionary and (nd_v as Dictionary).has("cluster") and (nd_v as Dictionary)["cluster"] != null:
			var ncid: int = int((nd_v as Dictionary)["cluster"])
			opened_in_cluster[ncid] = int(opened_in_cluster.get(ncid, 0)) + 1
	var focus: Array = (sc["arch_focus"] as Dictionary).get(stub.archetype, []) as Array
	if focus.is_empty() and rec.get("linh_can") is Dictionary:
		var strong: String = LinhCan.from_dict(rec["linh_can"] as Dictionary).strongest_element()
		if strong != "":
			focus = [strong]
	var focus_groups: Dictionary = {}
	for f_v in focus:
		var fg: String = str(focus_group_map.get(str(f_v), ""))
		if fg != "":
			focus_groups[fg] = true
	var has_companions: bool = not stub.beasts.is_empty() or not stub.insect_colonies.is_empty()
	var cands: Array = []
	for cid in unlocked:
		var ckey: String = str(cid)
		if stub.dao_do_masteries.has(ckey):
			continue
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		if gid == "":
			continue
		var g_score: float = 0.4
		if focus_groups.has(gid):
			g_score = 3.0
		elif gid == "metal_blade":
			g_score = 2.6 if (stub.archetype == "kiem_tu" or stub.archetype == "luyen_khi") else 2.0
		elif _GROUP_PRIORITY_HIGH.has(gid):
			g_score = 2.2
		elif gid == "companion":
			g_score = 2.5 if (has_companions or stub.archetype == "ngu_thu") else 0.3
		elif gid == "formation_alchemy" or gid == "evasion_shadow":
			g_score = 1.2
		elif _GROUP_PRIORITY_ELEM.has(gid):
			g_score = 1.4
		var inv_n: int = int(opened_in_cluster.get(cid, 1))
		for raw_opt in DaoDoMastery.group_options(gd, gid):
			if not (raw_opt is Dictionary):
				continue
			var opt: Dictionary = raw_opt as Dictionary
			var mid: String = str(opt.get("id", "")).strip_edges()
			if mid == "":
				continue
			var score: float = g_score + (minf(2.5, float(inv_n) * 0.45) if float(opt.get("cluster_amp_pct", 0.0)) > 0.0 else 0.0)
			if opt.get("mods") is Array:
				for raw_m in opt["mods"] as Array:
					if raw_m is Dictionary and combat_stats.has(str((raw_m as Dictionary).get("stat", ""))):
						score += 0.8
			cands.append({"cluster_id": cid, "mastery_id": mid, "score": score, "tie": RngUtils.stable_hash("npc_mastery:%s:%d:%s" % [stub.id, cid, mid])})
	if cands.is_empty():
		return false
	cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a["score"]), float(b["score"])):
				return float(a["score"]) > float(b["score"])
			if int(a["tie"]) != int(b["tie"]):
				return int(a["tie"]) < int(b["tie"])
			return int(a["cluster_id"]) < int(b["cluster_id"]) if int(a["cluster_id"]) != int(b["cluster_id"]) else str(a["mastery_id"]) < str(b["mastery_id"])
	)
	var sim: Dictionary = Character.normalize_dao_do_masteries(stub.dao_do_masteries); var picks: Dictionary = {}
	for cand_v in cands:
		if picks.size() >= slots_left: break
		var cand: Dictionary = cand_v as Dictionary
		var cid2: int = int(cand["cluster_id"]); var mid2: String = str(cand["mastery_id"]); var ckey2: String = str(cid2)
		if not sim.has(ckey2) and bool(DaoDoMastery.can_allocate(stub, gd, tree, cid2, mid2, sim).get("ok", false)):
			sim[ckey2] = mid2; picks[ckey2] = mid2
	var changed: bool = false
	if not picks.is_empty():
		DaoDoMastery.apply_masteries(stub, gd, tree, picks)
		if stub.dao_do_masteries.size() != cur_d.size():
			rec["dao_do_masteries"] = Character.normalize_dao_do_masteries(stub.dao_do_masteries); changed = true
	stub.tree_nodes = []; stub.beasts = []; stub.insect_colonies = []; stub.dao_do_masteries = {}
	return changed


## Returns cached pre-sliced name tables for [param gd] (zero per-NPC string slicing).
static func names_cfg(gd: GameData) -> Dictionary:
	var n: Dictionary = gd.names()
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_names_cfg_cache, gid, gd, "n_ref", n)
	if not hit.is_empty():
		return hit
	var raw_s: Array = n.surnames as Array
	var sn: int = raw_s.size()
	var surnames := PackedStringArray(); surnames.resize(sn)
	var s_tails := PackedStringArray(); s_tails.resize(sn)
	var s_prefs := PackedStringArray(); s_prefs.resize(sn)
	for i in sn:
		var s: String = str(raw_s[i])
		surnames[i] = s
		s_tails[i] = s.get_slice(" ", s.get_slice_count(" ") - 1)
		s_prefs[i] = s + " "
	var raw_gf: Array = n.given_female as Array
	var gfn: int = raw_gf.size()
	var g_fem := PackedStringArray(); g_fem.resize(gfn)
	var gf_heads := PackedStringArray(); gf_heads.resize(gfn)
	for i in gfn:
		var g: String = str(raw_gf[i])
		g_fem[i] = g
		gf_heads[i] = g.get_slice(" ", 0)
	var raw_gm: Array = n.given_male as Array
	var gmn: int = raw_gm.size()
	var g_male := PackedStringArray(); g_male.resize(gmn)
	var gm_heads := PackedStringArray(); gm_heads.resize(gmn)
	for i in gmn:
		var g: String = str(raw_gm[i])
		g_male[i] = g
		gm_heads[i] = g.get_slice(" ", 0)
	var out := {
		"_wr": weakref(gd), "n_ref": n,
		"surnames": surnames, "s_tails": s_tails, "s_prefs": s_prefs,
		"given_female": g_fem, "gf_heads": gf_heads,
		"given_male": g_male, "gm_heads": gm_heads,
	}
	_prune_cache(_names_cfg_cache)
	_names_cfg_cache[gid] = out
	return out


## Zero-slice fast path for [method BuildGenerator.person_name] with 100% identical RNG draws and output.
static func person_name_fast(gd: GameData, rng: RandomNumberGenerator, gender: String) -> String:
	var ncfg: Dictionary = names_cfg(gd)
	var surnames: PackedStringArray = ncfg["surnames"]
	if surnames.is_empty():
		return ""
	var s_idx: int = rng.randi_range(0, surnames.size() - 1)
	var surname: String = surnames[s_idx]
	var is_fem: bool = (gender == "female")
	var givens: PackedStringArray = ncfg["given_female"] if is_fem else ncfg["given_male"]
	var gn: int = givens.size()
	if gn == 0:
		return surname
	var s_tail: String = (ncfg["s_tails"] as PackedStringArray)[s_idx]
	var s_pref: String = (ncfg["s_prefs"] as PackedStringArray)[s_idx]
	var g_heads: PackedStringArray = ncfg["gf_heads"] if is_fem else ncfg["gm_heads"]
	var g_idx: int = rng.randi_range(0, gn - 1)
	var given: String = givens[g_idx]
	for _step in gn:
		if given != surname and not given.begins_with(s_pref) and g_heads[g_idx] != s_tail:
			break
		g_idx = (g_idx + 1) % gn
		given = givens[g_idx]
	return "%s %s" % [surname, given]


## Returns cached read-only NPC edge chances and perks array for [param gd].
static func edges_cfg(gd: GameData) -> Dictionary:
	var cfg: Dictionary = ProgressionEdges.config(gd)
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_edges_cfg_cache, gid, gd, "cfg_ref", cfg)
	if not hit.is_empty():
		return hit
	var npc_d: Dictionary = cfg.get("npc", {}) as Dictionary
	var out := {
		"_wr": weakref(gd), "cfg_ref": cfg,
		"rich_chance": float(Dictionary(npc_d.get("rich_family", {})).get("chance", 0.0)),
		"blessing_chance": float(Dictionary(npc_d.get("blessing", {})).get("chance", 0.0)),
		"perks": cfg.get("perks", []) as Array,
	}
	_prune_cache(_edges_cfg_cache)
	_edges_cfg_cache[gid] = out
	return out


## Fast path for [method ProgressionEdges.assign_npc_edges] with identical RNG draws and edge outcomes.
static func assign_npc_edges_fast(c: Character, gd: GameData, rng: RandomNumberGenerator) -> void:
	var ecfg: Dictionary = edges_cfg(gd)
	var rc: float = float(ecfg["rich_chance"])
	if not is_nan(rc) and rc > 0.0 and (rc >= 1.0 or rng.randf() < rc):
		c.background = "rich_family"
	var bc: float = float(ecfg["blessing_chance"])
	if not is_nan(bc) and bc > 0.0 and (bc >= 1.0 or rng.randf() < bc):
		var all_perks: Array = ecfg["perks"] as Array
		if not all_perks.is_empty():
			var picked: Variant = all_perks[rng.randi_range(0, all_perks.size() - 1)]
			if picked is Dictionary and (picked as Dictionary).has("id"):
				ProgressionEdges.apply_birth(c, gd, str((picked as Dictionary).id))


## Returns cached per-[GameData] person-creation constants (ages, climb years, people_cfg, world_gen ref).
static func create_cfg(gd: GameData, sc: Dictionary) -> Dictionary:
	var wg: Dictionary = gd.world_gen()
	var cult: Dictionary = gd.cultivation_rules()
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_create_cfg_cache, gid, gd, "wg_ref", wg)
	if not hit.is_empty() and is_same(hit.get("cult_ref"), cult) and is_same(hit.get("sc_ref"), sc):
		return hit
	var people_cfg: Dictionary = sc["people_cfg"] as Dictionary
	var realms_n: int = int(sc["realms_n"])
	var st_max: PackedInt32Array = sc["st_max"]
	var raw_age_min: Array = people_cfg.age_min_by_realm as Array
	var age_min := PackedFloat64Array(); age_min.resize(realms_n)
	var climb_y := PackedFloat64Array(); climb_y.resize(realms_n)
	var spy: float = maxf(1.0, float(cult.get("seasons_per_year", 4)))
	var raw_ns: Variant = Dictionary(wg.get("tick", {})).get("npc_cultivation_seasons_per_stage", 14.0)
	var ns_is_arr: bool = raw_ns is Array and not (raw_ns as Array).is_empty()
	var ns_arr: Array = raw_ns as Array if ns_is_arr else []
	var ns_scalar: float = maxf(1.0, float(raw_ns)) if not ns_is_arr else 14.0
	for ri in realms_n:
		age_min[ri] = float(raw_age_min[ri]) if ri < raw_age_min.size() else 0.0
		var sm: int = maxi(0, st_max[ri])
		if sm > 0:
			var ns: float = maxf(1.0, float(ns_arr[clampi(ri, 0, ns_arr.size() - 1)])) if ns_is_arr else ns_scalar
			climb_y[ri] = float(sm) * ns / spy
		else:
			climb_y[ri] = 0.0
	var out := {
		"_wr": weakref(gd), "wg_ref": wg, "cult_ref": cult, "sc_ref": sc,
		"people_cfg": people_cfg, "archetypes": wg.archetypes as Array,
		"female_chance": float(people_cfg.female_chance), "keep_chance": float(sc["nb_ref"].archetype_keep_chance),
		"age_max_lifespan_frac": float(people_cfg.age_max_lifespan_frac),
		"age_min_by_realm": age_min, "climb_years": climb_y,
	}
	_prune_cache(_create_cfg_cache)
	_create_cfg_cache[gid] = out
	return out


## Returns a cached read-only focus [Array] for `(start_id, arch_id)` matching [method BuildGenerator._focus_of].
static func focus_of_cached(c: Character, gd: GameData, tree: DaoDoTree, sc: Dictionary) -> Array:
	var start_id: String = ""
	if tree != null and not c.tree_nodes.is_empty():
		start_id = str(tree.start_of.get(int(c.tree_nodes[0]), ""))
	var arch_id: String = c.archetype
	var arch_focus_map: Dictionary = sc["arch_focus"] as Dictionary
	var gid: int = gd.get_instance_id()
	var hit: Dictionary = _hit_gd(_focus_cache, gid, gd, "af_ref", arch_focus_map)
	if hit.is_empty():
		hit = {"_wr": weakref(gd), "af_ref": arch_focus_map, "by_key": {}}
		_prune_cache(_focus_cache)
		_focus_cache[gid] = hit
	var by_key: Dictionary = hit["by_key"] as Dictionary
	var ckey: String = "%s|%s" % [start_id, arch_id]
	var cached: Variant = by_key.get(ckey)
	var focus: Array
	if cached is Array:
		focus = cached as Array
	else:
		focus = []
		if start_id != "":
			focus.append(start_id)
		for f in arch_focus_map.get(arch_id, []) as Array:
			var fs: String = str(f)
			if fs != "" and not focus.has(fs):
				focus.append(fs)
		by_key[ckey] = focus
	if not focus.is_empty():
		return focus
	var strongest: String = c.linh_can.strongest_element()
	return [strongest] if strongest != "" else []


static func _bump_one_tech_layer(techs: Dictionary, tk: String, cap_base: int) -> void:
	var entry_v: Variant = techs.get(tk)
	if not (entry_v is Dictionary):
		return
	var entry: Dictionary = entry_v as Dictionary
	var def_v: Variant = entry.get("def")
	var def_layers: int = maxi(1, int((def_v as Dictionary).get("layers", 1))) if def_v is Dictionary else 1
	var cap: int = maxi(1, mini(cap_base, def_layers))
	var cur: int = int(entry.get("layer", 1))
	if cur < cap:
		entry["layer"] = mini(cur + 1, cap)


## Advances each unique slotted technique in [param c] by +1 layer (up to realm cap) without temporary Array/Dict allocs.
static func advance_slotted_one_layer(c: Character, layers_per_realm: int) -> void:
	var techs: Dictionary = c.techniques
	if techs.is_empty():
		return
	var cap_base: int = layers_per_realm * (c.realm_index + 1)
	var mt: String = c.main_tech
	var st: String = c.second_tech
	if mt != "":
		_bump_one_tech_layer(techs, mt, cap_base)
	if st != "" and st != mt:
		_bump_one_tech_layer(techs, st, cap_base)
	var aux: Array = c.aux_tech
	if not aux.is_empty():
		var prev_a: String = ""
		for i in aux.size():
			var ax: Variant = aux[i]
			if ax == null:
				continue
			var aks: String = ax if ax is String else str(ax)
			if aks != "" and aks != mt and aks != st and aks != prev_a:
				var dup: bool = false
				for j in i:
					var aj: Variant = aux[j]
					if aj != null and (aj if aj is String else str(aj)) == aks:
						dup = true
						break
				if not dup:
					_bump_one_tech_layer(techs, aks, cap_base)
				prev_a = aks


## Fast path for [method BuildGenerator._has_basic_diag_elig] using [method WorldDB.peek_record] and cached sect curricula.
static func has_basic_diag_elig_fast(c: Character, gd: GameData, db: WorldDB, meta: Dictionary) -> bool:
	var entries: Array = meta["entries"] as Array
	if entries.is_empty() or c.realm_index < int(meta["min_realm_min"]):
		return false
	var tp: int = c.skill_level("tran_phap")
	if tp < int(meta["min_skill_min"]):
		return false
	var is_sect: bool = c.sect_id != ""
	var starter_id: String = str(meta["starter_id"])
	var sect_allowed: Dictionary = _sect_allowed_diags_fast(gd, db, c.sect_id, c.sect_rank, meta) if is_sect else {}
	for raw_e in entries:
		var e: Dictionary = raw_e as Dictionary
		var eid: String = str(e["id"])
		if (is_sect and eid != starter_id and not sect_allowed.has(eid)) or (not is_sect and int(e["grade"]) > 1):
			continue
		if int(e["realm_min"]) <= c.realm_index and int(e["skill_min"]) <= tp:
			return true
	return false


static func _as_d(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _as_a(v: Variant, fallback: Array = []) -> Array:
	return v as Array if v is Array else fallback


static func _s(v: Variant) -> String:
	return "" if v == null else (v if v is String else str(v))


static func _gf(gd: GameData, reg: DataRegistry, fname: String) -> Variant:
	return gd.file(fname) if reg.has_file(fname) else null


static func _scan_rows_diag(rows: Array, check_slot_risk: bool) -> bool:
	for r in rows:
		if not (r is Dictionary): continue
		var rd: Dictionary = r as Dictionary
		var sc: Variant = rd.get("scope", null)
		if sc == null or (sc is Array and (sc as Array).is_empty()):
			var st: String = str(rd.get("stat", rd.get("key", "")))
			if _DIAG_CORE_STATS.has(st): return true
			if check_slot_risk and ((st == "artifact_slots" and float(rd.get("value", 0.0)) < 0.0) or (st == "single_artifact" and float(rd.get("value", 1.0)) > 0.0)):
				return true
		var sub_v: Variant = rd.get("mods")
		if sub_v is Array and _scan_rows_diag(sub_v as Array, check_slot_risk): return true
	return false


static func _dict_touches_diag(d: Dictionary) -> bool:
	return d.has("bonus_slots") or d.has("reserve_eff_pct")


static func _rows_hit_diag(rows: Array, check_slot_risk: bool) -> bool:
	return not rows.is_empty() and _scan_rows_diag(rows, check_slot_risk)


static func _npc_traits_hit(nt: Dictionary, bad_set: Dictionary) -> bool:
	if nt.is_empty() or bad_set.is_empty(): return false
	for k in nt:
		var v: Variant = nt[k]
		if v is String and bad_set.has(v): return true
		if v is Dictionary and (v as Dictionary).get("id") != null and bad_set.has(str((v as Dictionary)["id"])): return true
		if v is Array:
			for el in v as Array:
				if el is String and bad_set.has(el): return true
				if el is Dictionary and (el as Dictionary).get("id") != null and bad_set.has(str((el as Dictionary)["id"])): return true
	return false


static func _eff_touches_res_map(ename: String, res_effs: Dictionary) -> bool:
	if res_effs.is_empty() or ename == "": return false
	var short: String = ename.split(" (")[0] if ename.contains(" (") else ename
	return short != "" and res_effs.has(short)


static func _apply_res_eff(ename: String, eff_seen: Dictionary, res_effs: Dictionary, p_res: float) -> float:
	if ename == "": return p_res
	var short: String = ename.split(" (")[0] if ename.contains(" (") else ename
	if short != "" and not eff_seen.has(short):
		eff_seen[short] = true
		var red_v: Variant = res_effs.get(short)
		if red_v is Dictionary and bool((red_v as Dictionary)["has_reserve"]):
			return p_res + float((red_v as Dictionary)["reserve"])
	return p_res


static func _try_push_art(aid: String, slot_count: int, lib_arts: Dictionary, has_el: Dictionary, seen_arts: Dictionary, arts: Array) -> void:
	if aid == "" or arts.size() >= slot_count or not lib_arts.has(aid) or seen_arts.has(aid): return
	var ar: Dictionary = lib_arts[aid] as Dictionary
	if _root_gate_ok_fast(ar.get("requires", {}), has_el):
		seen_arts[aid] = true
		arts.append({"id": str(ar.get("id", aid)), "tags": _as_a(ar.get("tags")).duplicate()})


static func _diag_fast_cfg(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(Diagrams.FILE): return {}
	var gid: int = gd.get_instance_id(); var frz: bool = gd.is_frozen()
	var hit: Variant = _diag_fast_cache.get(gid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("_wr")
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), gd):
			if frz and bool(hd.get("frozen", false)): return hd
			var rc: DataRegistry = gd.registry
			var dcfg_c: Variant = Diagrams.cfg(gd)
			var raw_dc: Array = _as_a((dcfg_c as Dictionary).get("diagrams")) if dcfg_c is Dictionary else []
			if (
				is_same(hd.get("reg"), rc) and is_same(hd.get("dcfg"), dcfg_c) and int(hd.get("diag_count", -1)) == raw_dc.size()
				and is_same(hd.get("teach"), Diagrams.teaching(gd) if rc.has_file(Diagrams.TEACH_FILE) else null)
				and is_same(hd.get("cl"), _gf(gd, rc, "combat_library")) and is_same(hd.get("ce"), _gf(gd, rc, "combat_engine"))
				and is_same(hd.get("fx"), _gf(gd, rc, "combat_effects")) and is_same(hd.get("isets"), _gf(gd, rc, "items_sets"))
				and is_same(hd.get("tr_f"), _gf(gd, rc, NpcTraits.FILE)) and is_same(hd.get("pb_f"), _gf(gd, rc, ProvinceBuildings.FILE))
				and is_same(hd.get("cap_f"), _gf(gd, rc, "dao_do_capabilities")) and is_same(hd.get("dm_f"), _gf(gd, rc, "dao_do_masteries"))
				and is_same(hd.get("edge_f"), _gf(gd, rc, "character_edges")) and is_same(hd.get("csl_f"), _gf(gd, rc, "character_stat_labels"))
				and is_same(hd.get("ca"), gd.attributes() if rc.has_file("character_attributes") else null)
				and is_same(hd.get("el_f"), gd.elements_file() if rc.has_file("character_elements") else null)
			):
				return hd
	var reg: DataRegistry = gd.registry
	var dcfg: Dictionary = Diagrams.cfg(gd); var raw_diags: Array = _as_a(dcfg.get("diagrams"))
	var teach_v: Variant = Diagrams.teaching(gd) if reg.has_file(Diagrams.TEACH_FILE) else null
	var cl_v: Variant = _gf(gd, reg, "combat_library"); var ce_v: Variant = _gf(gd, reg, "combat_engine")
	var fx_v: Variant = _gf(gd, reg, "combat_effects"); var isets_v: Variant = _gf(gd, reg, "items_sets")
	var tr_v: Variant = _gf(gd, reg, NpcTraits.FILE); var pb_v: Variant = _gf(gd, reg, ProvinceBuildings.FILE)
	var cap_v: Variant = _gf(gd, reg, "dao_do_capabilities"); var dm_v: Variant = _gf(gd, reg, "dao_do_masteries")
	var edge_v: Variant = _gf(gd, reg, "character_edges"); var csl_v: Variant = _gf(gd, reg, "character_stat_labels")
	var ca_v: Variant = gd.attributes() if reg.has_file("character_attributes") else null
	var el_v: Variant = gd.elements_file() if reg.has_file("character_elements") else null
	var cl: Dictionary = _as_d(cl_v); var ce: Dictionary = _as_d(ce_v); var fx: Dictionary = _as_d(fx_v)
	var ca: Dictionary = _as_d(ca_v); var isets: Dictionary = _as_d(isets_v)
	var c_consts: Dictionary = _as_d(cl.get("constants"))
	var raw_slots: Array = _as_a(c_consts.get("slots_by_realm"), [3, 4, 5, 6, 7])
	var slots_arr := PackedInt32Array(); slots_arr.resize(raw_slots.size())
	for si in raw_slots.size(): slots_arr[si] = int(raw_slots[si])
	var eff_lib: Dictionary = _as_d(fx.get("effects")); var res_effs: Dictionary = {}
	for ek in eff_lib:
		var ed_v: Variant = eff_lib[ek]
		if not (ed_v is Dictionary) or (ed_v as Dictionary).get("not_run", false): continue
		var ed: Dictionary = ed_v as Dictionary
		var rv: Variant = ed.get("reserve", null)
		if bool(ed.get("no_ward", false)) or rv != null:
			res_effs[str(ek)] = {"has_reserve": rv != null, "reserve": float(rv) if rv != null else 0.0}
	var max_diag_res: float = 0.0
	for raw_d in raw_diags:
		if raw_d is Dictionary: max_diag_res = maxf(max_diag_res, float((raw_d as Dictionary).get("reserve_share", 0.0)))
	var cap17_bs: float = -1.0; var cap_nonneg: bool = true
	for raw_c in _as_a(_as_d(cap_v).get("capabilities")):
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary; var cid: int = int(cd.get("id", -1)); var prm: Dictionary = _as_d(cd.get("params"))
			if cid == 17: cap17_bs = float(prm.get("bonus_slots", -1.0))
			elif (cid == 2 or cid == 3) and int(prm.get("slots", 0)) < 0: cap_nonneg = false
	var curves: Dictionary = _as_d(ca.get("bonus_curves")); var ceils: Dictionary = _as_d(ca.get("bonus_ceilings"))
	var curve_ceil_diag: bool = float(curves.get("bonus_slots", 0.0)) > 0.0 or float(curves.get("reserve_eff_pct", 0.0)) > 0.0 or float(ceils.get("bonus_slots", -1.0)) >= 0.0 or float(ceils.get("reserve_eff_pct", -1.0)) >= 0.0
	var edge_has_diag: bool = false
	if edge_v is Dictionary:
		for pk in ProgressionEdges.perks(gd):
			if pk is Dictionary and _scan_rows_diag(_as_a((pk as Dictionary).get("effects")), false): edge_has_diag = true; break
		if not edge_has_diag:
			for pv in _as_d(ProgressionEdges.config(gd).get("protagonist")).values():
				if (pv is Array and _scan_rows_diag(pv as Array, false)) or (pv is Dictionary and _dict_touches_diag(pv as Dictionary)): edge_has_diag = true; break
	var hall_has_diag: bool = false
	for hk in _as_d(_as_d(pb_v).get("kinds")):
		var kd: Dictionary = _as_d(_as_d(_as_d(pb_v).get("kinds"))[hk])
		if _dict_touches_diag(_as_d(kd.get("member_stats"))) or _dict_touches_diag(_as_d(kd.get("seat_stats"))): hall_has_diag = true; break
	var variant_has_diag: bool = false
	if el_v is Dictionary:
		for vdef in gd.variant_defs():
			if vdef is Dictionary:
				for vfx in gd.variant_effects(str((vdef as Dictionary).get("id", ""))):
					if vfx is Dictionary and _DIAG_CORE_STATS.has(str((vfx as Dictionary).get("stat", ""))): variant_has_diag = true; break
			if variant_has_diag: break
	var sets_has_diag_or_res: bool = false
	for raw_s in _as_a(isets.get("sets")):
		if not (raw_s is Dictionary): continue
		for raw_b in _as_a((raw_s as Dictionary).get("bonuses")):
			if raw_b is Dictionary:
				var bd: Dictionary = raw_b as Dictionary; var bef: Variant = bd.get("effect", null)
				if (bef != null and _eff_touches_res_map(str(bef), res_effs)) or _scan_rows_diag(_as_a(bd.get("modifiers")), false):
					sets_has_diag_or_res = true; break
		if sets_has_diag_or_res: break
	var bad_traits_diag: Dictionary = {}
	if tr_v is Dictionary:
		var by_id: Dictionary = _as_d(NpcTraits.catalogue(gd).get("by_id"))
		for tid_k in by_id:
			var tr: Dictionary = _as_d(by_id[tid_k])
			var bad: bool = _DIAG_CORE_STATS.has(str(tr.get("stat", "")))
			if not bad:
				for gk in ["boon", "cost", "rows"]:
					if _scan_rows_diag(_as_a(tr.get(gk)), false): bad = true; break
			if not bad:
				for tier in _as_a(tr.get("tiers")):
					if tier is Dictionary and (_dict_touches_diag(_as_d((tier as Dictionary).get("talent"))) or _scan_rows_diag(_as_a((tier as Dictionary).get("rows")), false)): bad = true; break
			if bad: bad_traits_diag[str(tid_k)] = true
	var bad_masteries_diag: Dictionary = {}; var re_masteries: Dictionary = {}
	for gk in _as_d(_as_d(dm_v).get("groups")):
		for raw_opt in _as_a(_as_d(_as_d(_as_d(dm_v).get("groups"))[gk]).get("options")):
			if not (raw_opt is Dictionary): continue
			var opt: Dictionary = raw_opt as Dictionary; var mid: String = str(opt.get("id", "")).strip_edges()
			if mid == "": continue
			var bad_m: bool = float(opt.get("cluster_amp_pct", 0.0)) < 0.0 or _eff_touches_res_map(str(opt.get("effect", "")).strip_edges(), res_effs)
			var has_re: bool = false
			for raw_md in _as_a(opt.get("mods")):
				if raw_md is Dictionary:
					var mst: String = str((raw_md as Dictionary).get("stat", (raw_md as Dictionary).get("key", "")))
					if mst == "bonus_slots": bad_m = true
					elif mst == "reserve_eff_pct":
						if float((raw_md as Dictionary).get("value", 0.0)) < 0.0: bad_m = true
						else: has_re = true
			if bad_m: bad_masteries_diag[mid] = true
			elif has_re: re_masteries[mid] = true
	var out := {
		"_wr": weakref(gd), "frozen": frz, "reg": reg, "dcfg": dcfg, "diag_count": raw_diags.size(),
		"teach": teach_v, "cl": cl_v, "ce": ce_v, "fx": fx_v, "ca": ca_v, "isets": isets_v,
		"tr_f": tr_v, "pb_f": pb_v, "cap_f": cap_v, "dm_f": dm_v, "el_f": el_v, "edge_f": edge_v, "csl_f": csl_v,
		"npc_use": bool(dcfg.get("npc_use", false)), "fit_min": float(dcfg.get("fit_min", 0.0)),
		"reserve_cap": float(_as_d(ce.get("K")).get("reserve_cap", 0.9)),
		"est_reserved_cap": float(_as_d(c_consts.get("file_defaults")).get("reserved_cap", 0.9)),
		"slots_by_realm": slots_arr, "lib_arts": _as_d(cl.get("arts")), "lib_items": _as_d(cl.get("items")),
		"lib_bases": _as_d(cl.get("bases")), "lib_tech_effects": _as_d(cl.get("tech_effects")),
		"to_engine": _as_d(_as_d(ce.get("CHARACTER_MODS")).get("scope_element")),
		"res_effs": res_effs, "max_diag_res": max_diag_res, "cap17_bonus_slots": cap17_bs,
		"cap_nonneg": cap_nonneg, "u_bonus_slots": 1.0 / gd.stat_precision("bonus_slots"),
		"curve_ceil_diag": curve_ceil_diag, "edge_has_diag": edge_has_diag, "hall_has_diag": hall_has_diag,
		"variant_has_diag": variant_has_diag, "sets_has_diag_or_res": sets_has_diag_or_res,
		"set_min_pieces": int(_as_d(isets.get("constants")).get("set_bonus_min_pieces", 2)),
		"bad_traits_diag": bad_traits_diag, "bad_masteries_diag": bad_masteries_diag, "re_masteries": re_masteries,
	}
	_prune_cache(_diag_fast_cache)
	_diag_fast_cache[gid] = out
	return out


static func _tree_hard_flags(tree: DaoDoTree, gd: GameData, hard_nids: Dictionary, cfg: Dictionary) -> Dictionary:
	if tree == null or hard_nids.is_empty(): return {}
	var tid: int = tree.get_instance_id(); var n_nodes: int = tree.nodes.size(); var fx_ref: Variant = cfg.get("fx")
	var hit: Variant = _tree_re_cache.get(tid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if hd.get("_wr") is WeakRef and is_same((hd["_wr"] as WeakRef).get_ref(), tree) and hd.get("_gwr") is WeakRef and is_same((hd["_gwr"] as WeakRef).get_ref(), gd) and int(hd.get("n_nodes", -1)) == n_nodes and is_same(hd.get("fx"), fx_ref):
			return hd["flags"] as Dictionary
	var res_effs: Dictionary = cfg["res_effs"] as Dictionary; var flags: Dictionary = {}; var nodes_map: Dictionary = tree.nodes
	for raw_nid in hard_nids:
		var nid: int = int(raw_nid); var nd_v: Variant = nodes_map.get(nid)
		if not (nd_v is Dictionary): flags[nid] = 8; continue
		var d: Dictionary = nd_v as Dictionary; var f: int = 0
		var ef_v: Variant = d.get("effect", null)
		if ef_v != null and _eff_touches_res_map(str(ef_v), res_effs): f |= 2
		for e in _as_a(d.get("effects")):
			if _eff_touches_res_map(str(e), res_effs): f |= 2; break
		var cap_v: Variant = d.get("capability", d.get("cap", null))
		if cap_v != null and (int(cap_v) == 15 or int(cap_v) == 17): f |= 4
		if _DIAG_CORE_STATS.has(str(d.get("flag", ""))): f |= 8
		var top_st: String = str(d.get("stat", ""))
		if top_st == "bonus_slots": f |= 8
		elif top_st == "reserve_eff_pct": f |= (8 if float(d.get("value", 0.0)) < 0.0 else 1)
		for blk in ["mods", "rows", "stats"]:
			var bv: Variant = d.get(blk)
			if bv is Array:
				for row in bv as Array:
					if row is Dictionary:
						var sk: String = str((row as Dictionary).get("stat", (row as Dictionary).get("key", "")))
						if sk == "bonus_slots": f |= 8
						elif sk == "reserve_eff_pct": f |= (8 if float((row as Dictionary).get("value", 0.0)) < 0.0 else 1)
			elif bv is Dictionary:
				var bd: Dictionary = bv as Dictionary
				if bd.has("bonus_slots"): f |= 8
				if bd.has("reserve_eff_pct"): f |= (8 if float(bd["reserve_eff_pct"]) < 0.0 else 1)
		flags[nid] = f
	_prune_cache(_tree_re_cache)
	_tree_re_cache[tid] = {"_wr": weakref(tree), "_gwr": weakref(gd), "n_nodes": n_nodes, "fx": fx_ref, "flags": flags}
	return flags


static func _tech_def_usable_fast(def_d: Dictionary, entry: Dictionary, el_d: Dictionary, var_d: Dictionary) -> bool:
	if bool(def_d.get("adapted_copy", false)) or bool(entry.get("adapted_copy", false)): return true
	var names: Array = _as_a(def_d.get("names"))
	if names.is_empty(): return true
	for id_v in names:
		var ids: String = id_v if id_v is String else str(id_v)
		if el_d.has(ids) or var_d.has(ids): return true
	return false


static func _root_gate_ok_fast(req: Variant, has_el: Dictionary) -> bool:
	if not (req is Dictionary) or (req as Dictionary).is_empty(): return true
	var rd: Dictionary = req as Dictionary
	var need: Variant = rd.get("root_has", [])
	if need is String:
		if not has_el.has(need): return false
	else:
		for el in _as_a(need):
			if not has_el.has(str(el)): return false
	var lack: Variant = rd.get("root_lacks", [])
	if lack is String:
		if has_el.has(lack): return false
	else:
		for el in _as_a(lack):
			if has_el.has(str(el)): return false
	return true


static func _sect_allowed_diags_fast(gd: GameData, db: WorldDB, sect_id: String, sect_rank: String, meta: Dictionary) -> Dictionary:
	var sect_allowed: Dictionary = {}
	var sect_key: String = str((db.peek_record("sects", sect_id) if db != null else {}).get("key", ""))
	if sect_key == "": sect_key = sect_id
	var gid: int = gd.get_instance_id(); var teach_ref: Variant = meta.get("teach", null)
	var chit: Dictionary = _hit_gd(_sect_taught_cache, gid, gd, "teach_ref", teach_ref)
	if chit.is_empty():
		chit = {"_wr": weakref(gd), "teach_ref": teach_ref, "by_sect": {}}
		_prune_cache(_sect_taught_cache); _sect_taught_cache[gid] = chit
	var by_sect: Dictionary = chit["by_sect"] as Dictionary
	var taught: Array = by_sect[sect_key] as Array if by_sect.has(sect_key) else Diagrams.taught_at(gd, sect_key)
	if not by_sect.has(sect_key): by_sect[sect_key] = taught
	for entry in taught:
		if entry is Dictionary and Diagrams.rank_reaches(sect_rank, str((entry as Dictionary).get("rank", ""))):
			sect_allowed[str((entry as Dictionary).get("id", ""))] = true
	return sect_allowed


static func _select_diag_from_scalars(
	gd: GameData, db: WorldDB, elig_meta: Dictionary, realm_index: int, sect_id: String, sect_rank: String,
	tran_phap: int, slot_count: int, max_res_add: float, arts: Array
) -> Dictionary:
	if arts.is_empty(): return {}
	var entries: Array = elig_meta["entries"] as Array
	if entries.is_empty(): return {}
	var starter_id: String = str(elig_meta["starter_id"]); var is_sect: bool = sect_id != ""
	var sect_allowed: Dictionary = _sect_allowed_diags_fast(gd, db, sect_id, sect_rank, elig_meta) if is_sect else {}
	var allowed: Array = []
	for raw_e in entries:
		var e: Dictionary = raw_e as Dictionary
		if is_sect:
			if str(e["id"]) != starter_id and not sect_allowed.has(str(e["id"])): continue
		elif int(e["grade"]) > 1: continue
		if int(e["realm_min"]) > realm_index or int(e["skill_min"]) > tran_phap or int(e["open_l1"]) > slot_count or float(e["reserve_share"]) > max_res_add:
			continue
		allowed.append(e["d"])
	if allowed.is_empty(): return {}
	var pick: Dictionary = Diagrams.choose(gd, allowed, arts)
	if pick.is_empty() or (pick.get("diagram", {}) as Dictionary).is_empty(): return {}
	return {"id": str((pick.diagram as Dictionary).id), "level": 1, "placement": Array(pick.placement).duplicate(), "lay": true}


static func _art_roles_match(gd: GameData, art: Dictionary, allowed: Array) -> bool:
	var r_list: Array = art["roles"] as Array if art.has("roles") else _as_a(gd.artifact_base(str(art.get("base", ""))).get("roles"))
	for rv in r_list:
		if allowed.has(rv): return true
	return false


static func _collect_base_slots_checked(eq_arr: Array, equip_slots: Dictionary, gd: GameData, db: WorldDB, sc: Dictionary) -> Dictionary:
	var base_slots: Dictionary = sc["base_slots"] as Dictionary; var slot_roles: Dictionary = sc["slot_roles"] as Dictionary; var base_names: Array = sc["base_names"] as Array
	var free: Dictionary = {}
	for bslot in base_names: free[bslot] = int(base_slots[bslot])
	var seen := {}; var valid_ids: Array = []; var arts: Dictionary = {}
	for raw_id in eq_arr:
		var item_id: String = raw_id if raw_id is String else str(raw_id)
		if seen.has(item_id): return {"ok": false}
		seen[item_id] = true
		if db == null: continue
		var art: Dictionary = db.peek_record("items", item_id)
		if not art.is_empty(): valid_ids.append(item_id); arts[item_id] = art
	var slot_of: Dictionary = {}
	for item_id in valid_ids:
		var want: String = _s(equip_slots.get(item_id))
		if want != "" and want != EquipSlots.EXTRA and int(free.get(want, 0)) > 0:
			var av: Variant = slot_roles.get(want)
			if av is Array and _art_roles_match(gd, arts[item_id] as Dictionary, av as Array):
				slot_of[item_id] = want; free[want] = int(free[want]) - 1
	var extra_count: int = 0
	for item_id in valid_ids:
		if slot_of.has(item_id): continue
		var placed: String = EquipSlots.EXTRA
		if _s(equip_slots.get(item_id)) != EquipSlots.EXTRA:
			for bslot in base_names:
				var av2: Variant = slot_roles.get(bslot)
				if int(free[bslot]) > 0 and av2 is Array and _art_roles_match(gd, arts[item_id] as Dictionary, av2 as Array):
					placed = str(bslot); free[bslot] = int(free[bslot]) - 1; break
		slot_of[item_id] = placed
		if placed == EquipSlots.EXTRA: extra_count += 1
	return {"ok": true, "used_ids": valid_ids, "arts": arts, "extra_count": extra_count}


static func _eval_npc_diagram_core(
	cfg: Dictionary, mode_select: bool, cur_diag: Dictionary, realm_index: int, sect_id: String, sect_rank: String, tran_phap: int,
	main_tech: String, second_tech: String, aux_tech: Array, techniques: Dictionary,
	el_d: Dictionary, var_d: Dictionary, road_d: Dictionary,
	tree_nodes: Array, caps: Array, npc_traits: Dictionary, dao_do_masteries: Dictionary,
	perks: Array, has_edge: bool, side_tree_ranks: Dictionary, way_nodes_open: Dictionary, formations_v: Variant,
	tie_rows: Array, trib_buffs: Array, quest_boons: Array, inter_buffs: Array,
	used_ids: Array, arts_by_id: Dictionary, check_slot_risk: bool,
	gd: GameData, db: WorldDB, tree: DaoDoTree, elig_meta: Dictionary, dmeta: Array
) -> Dictionary:
	if cfg.is_empty(): return {"handled": false}
	if not bool(cfg["npc_use"]):
		return {"handled": true, "changed": false, "diagram": {}} if (mode_select or cur_diag.is_empty()) else {"handled": false}
	if bool(cfg["curve_ceil_diag"]) or not side_tree_ranks.is_empty() or not way_nodes_open.is_empty(): return {"handled": false}
	if (formations_v is Array and not (formations_v as Array).is_empty()) or (formations_v is Dictionary and not (formations_v as Dictionary).is_empty()): return {"handled": false}
	if (bool(cfg["edge_has_diag"]) and (not perks.is_empty() or has_edge)) or (sect_id != "" and bool(cfg["hall_has_diag"])) or (not var_d.is_empty() and bool(cfg["variant_has_diag"])): return {"handled": false}
	if _npc_traits_hit(npc_traits, cfg["bad_traits_diag"] as Dictionary): return {"handled": false}
	var saw_reserve_eff: bool = false
	if not dao_do_masteries.is_empty():
		var bad_m: Dictionary = cfg["bad_masteries_diag"] as Dictionary; var re_m: Dictionary = cfg["re_masteries"] as Dictionary
		for mk in dao_do_masteries:
			var mid: String = str(dao_do_masteries[mk])
			if bad_m.has(mid): return {"handled": false}
			if re_m.has(mid): saw_reserve_eff = true
	if _rows_hit_diag(tie_rows, check_slot_risk) or _rows_hit_diag(trib_buffs, check_slot_risk) or _rows_hit_diag(quest_boons, check_slot_risk) or _rows_hit_diag(inter_buffs, check_slot_risk):
		return {"handled": false}
	var has_cap15: bool = false; var has_cap17: bool = false
	for raw_c in caps:
		var cid: int = int(raw_c)
		if cid == 15: has_cap15 = true
		elif cid == 17: has_cap17 = true
	var u_bs: float = float(cfg["u_bonus_slots"])
	var q_bs: int = int(floorf(float(cfg["cap17_bonus_slots"]) * u_bs + 1e-6)) if has_cap17 else 0
	var slots_arr: PackedInt32Array = cfg["slots_by_realm"] as PackedInt32Array
	var slot_count: int = maxi(1, int(slots_arr[clampi(realm_index, 0, maxi(0, slots_arr.size() - 1))]) + int(roundf(float(q_bs) / u_bs)))
	var tree_fx_ids := PackedInt32Array()
	if not tree_nodes.is_empty() and dmeta.size() > 2 and not (dmeta[2] as Dictionary).is_empty():
		var tflags: Dictionary = _tree_hard_flags(tree, gd, dmeta[2] as Dictionary, cfg)
		for raw_n in tree_nodes:
			var nid: int = int(raw_n); var f: int = int(tflags.get(nid, 0))
			if f == 0: continue
			if (f & 8) != 0: return {"handled": false}
			if (f & 1) != 0: saw_reserve_eff = true
			if (f & 2) != 0: tree_fx_ids.append(nid)
	var to_engine: Dictionary = cfg["to_engine"] as Dictionary; var has_el: Dictionary = {}
	if not to_engine.is_empty():
		for src_d in [el_d, var_d, road_d]:
			for el in src_d as Dictionary:
				var els: String = el if el is String else str(el)
				if to_engine.has(els):
					var pv: float = float(road_d.get(els, 0.0)) + (float(el_d[els]) if el_d.has(els) else float(var_d.get(els, 0.0)))
					if pv > 0.0: has_el[str(to_engine[els])] = true
	var lib_arts: Dictionary = cfg["lib_arts"] as Dictionary; var lib_items: Dictionary = cfg["lib_items"] as Dictionary
	var lib_bases: Dictionary = cfg["lib_bases"] as Dictionary; var lib_te: Dictionary = cfg["lib_tech_effects"] as Dictionary
	var res_effs: Dictionary = cfg["res_effs"] as Dictionary
	var arts: Array = []; var seen_arts: Dictionary = {}; var eff_seen: Dictionary = {}; var p_res: float = 0.0
	var main_usable: bool = false; var slotted: Array = []
	if main_tech != "":
		slotted.append(main_tech)
		var me_v: Variant = techniques.get(main_tech)
		if me_v is Dictionary and not (me_v as Dictionary).is_empty():
			main_usable = _tech_def_usable_fast(_as_d((me_v as Dictionary).get("def")), me_v as Dictionary, el_d, var_d)
	if second_tech != "":
		if main_usable: slotted.append(second_tech)
		else:
			var se_v: Variant = techniques.get(second_tech)
			if se_v is Dictionary:
				var sdef: Dictionary = _as_d((se_v as Dictionary).get("def"))
				if _rows_hit_diag(_as_a(sdef.get("bonuses")), check_slot_risk) or _rows_hit_diag(_as_a(sdef.get("passives")), check_slot_risk): return {"handled": false}
	for ax in aux_tech:
		var axs: String = _s(ax)
		if axs != "": slotted.append(axs)
	for ks in slotted:
		var e_v: Variant = techniques.get(ks)
		if not (e_v is Dictionary) or (e_v as Dictionary).is_empty(): continue
		var e: Dictionary = e_v as Dictionary; var def_d: Dictionary = _as_d(e.get("def"))
		if _rows_hit_diag(_as_a(def_d.get("bonuses")), check_slot_risk) or _rows_hit_diag(_as_a(def_d.get("passives")), check_slot_risk): return {"handled": false}
		if not _tech_def_usable_fast(def_d, e, el_d, var_d): continue
		var layer: int = int(e.get("layer", 1))
		if arts.size() < slot_count:
			for raw_ab in _as_a(def_d.get("abilities")):
				if arts.size() >= slot_count: break
				if raw_ab is Dictionary and layer >= int((raw_ab as Dictionary).get("unlock_layer", 1)):
					_try_push_art(str((raw_ab as Dictionary).get("ability_id", "")), slot_count, lib_arts, has_el, seen_arts, arts)
		var te_v: Variant = def_d.get("effects")
		var te_list: Array = te_v as Array if (te_v is Array and not (te_v as Array).is_empty()) else _as_a(lib_te.get(str(def_d.get("tech_id", ks))))
		for raw_ef in te_list:
			if raw_ef is Dictionary and layer < int((raw_ef as Dictionary).get("unlock_layer", 1)): continue
			p_res = _apply_res_eff(str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef), eff_seen, res_effs, p_res)
	var worn_named_count: int = 0
	for iid in used_ids:
		var it: Dictionary = arts_by_id[iid] as Dictionary
		if _rows_hit_diag(_as_a(it.get("affixes")), check_slot_risk) or _rows_hit_diag(_as_a(it.get("modifiers")), check_slot_risk): return {"handled": false}
		var named: String = _s(it.get("named"))
		if named != "":
			worn_named_count += 1
			if not lib_items.has(named): continue
			var it_lib: Dictionary = lib_items[named] as Dictionary
			for raw_w in _as_a(it_lib.get("wards")):
				if raw_w is Dictionary and str(_as_d((raw_w as Dictionary).get("fields")).get("model", "")) == "reserved": return {"handled": false}
			if arts.size() < slot_count:
				for raw_aid in _as_a(it_lib.get("arts")):
					if arts.size() >= slot_count: break
					_try_push_art(str(raw_aid), slot_count, lib_arts, has_el, seen_arts, arts)
			for raw_ra in _as_a(it_lib.get("reserve_arts")):
				if raw_ra is Dictionary: p_res += float((raw_ra as Dictionary).get("reserve", 0.0))
			for raw_ief in _as_a(it_lib.get("effects")): p_res = _apply_res_eff(str(raw_ief), eff_seen, res_effs, p_res)
		else:
			var b: Dictionary = _as_d(lib_bases.get(str(it.get("base", "")))); var roles: Array = _as_a(b.get("roles"))
			var cw_v: Variant = b.get("common_ward", null)
			if cw_v is Dictionary and not roles.is_empty() and (str(roles[0]) == "body_gear" or str(roles[0]) == "ward_gear") and str(_as_d((cw_v as Dictionary).get("fields")).get("model", "")) == "reserved":
				return {"handled": false}
			if arts.size() < slot_count and roles.has("weapon"):
				_try_push_art(str(b.get("common_art", "")), slot_count, lib_arts, has_el, seen_arts, arts)
	if worn_named_count >= int(cfg["set_min_pieces"]) and bool(cfg["sets_has_diag_or_res"]): return {"handled": false}
	if not tree_fx_ids.is_empty():
		if tree_fx_ids.size() > 1: tree_fx_ids.sort()
		for nid in tree_fx_ids:
			var te_name: Variant = tree.effect_name_for_node(nid)
			if te_name != null: p_res = _apply_res_eff(str(te_name), eff_seen, res_effs, p_res)
	p_res = minf(float(cfg["est_reserved_cap"]), maxf(0.0, p_res))
	var reserve_cap: float = float(cfg["reserve_cap"]); var max_res_add: float = reserve_cap + 1e-9 - p_res
	var cur_rec_d: Dictionary = {} if (mode_select or cur_diag.is_empty()) else Diagrams.record_of(gd, str(cur_diag.get("id", "")))
	if saw_reserve_eff and maxf(float(cfg["max_diag_res"]), float(cur_rec_d.get("reserve_share", 0.0))) > max_res_add:
		return {"handled": false}
	if mode_select or cur_diag.is_empty():
		var picked: Dictionary = _select_diag_from_scalars(gd, db, elig_meta, realm_index, sect_id, sect_rank, tran_phap, slot_count, max_res_add, arts)
		return {"handled": true, "changed": picked != cur_diag, "diagram": picked}
	var l_eff: int = Diagrams.level_eff(gd, maxi(1, int(cur_diag.get("level", 1))), tran_phap, has_cap15, int(cur_rec_d.get("max_level", 99))) if not cur_rec_d.is_empty() else 1
	if cur_rec_d.is_empty() or not bool(Diagrams.can_set(cur_rec_d, slot_count, p_res, 0.0, reserve_cap, l_eff).ok):
		var picked2: Dictionary = _select_diag_from_scalars(gd, db, elig_meta, realm_index, sect_id, sect_rank, tran_phap, slot_count, max_res_add, arts)
		return {"handled": true, "changed": picked2 != cur_diag, "diagram": picked2}
	var pl: Dictionary = Diagrams.place_for(gd, cur_rec_d, arts, l_eff)
	if float(pl.fit) <= float(cfg["fit_min"]):
		var picked3: Dictionary = _select_diag_from_scalars(gd, db, elig_meta, realm_index, sect_id, sect_rank, tran_phap, slot_count, max_res_add, arts)
		return {"handled": true, "changed": picked3 != cur_diag, "diagram": picked3}
	var new_pl: Array = Array(pl.placement).duplicate()
	if new_pl != _as_a(cur_diag.get("placement")):
		var next_d: Dictionary = cur_diag.duplicate(true); next_d["placement"] = new_pl
		return {"handled": true, "changed": true, "diagram": next_d}
	return {"handled": true, "changed": false, "diagram": cur_diag}


static func _check_clean_extra_slots(
	extra_count: int, realm_index: int, sc: Dictionary, cfg_c: Dictionary,
	gd_slot_risk: Dictionary, tree_slot_flags: Array, dao_do_masteries: Dictionary, tree_nodes: Array
) -> bool:
	var by_r: Array = sc["extra_by_realm"] as Array
	if by_r.is_empty(): return false
	var realm_extra: int = int(by_r[clampi(realm_index, 0, by_r.size() - 1)])
	if not bool(cfg_c["cap_nonneg"]) or extra_count > realm_extra or bool(gd_slot_risk.get("has_neg", true)) or (bool(gd_slot_risk.get("has_single", true)) and extra_count > mini(1, realm_extra)) or not dao_do_masteries.is_empty():
		return false
	if not tree_nodes.is_empty():
		if tree_slot_flags.size() < 3: return false
		var neg_set: Dictionary = tree_slot_flags[1] as Dictionary; var single_set: Dictionary = tree_slot_flags[2] as Dictionary
		var check_single: bool = extra_count > mini(1, realm_extra)
		for raw_n in tree_nodes:
			var nid: int = int(raw_n)
			if neg_set.has(nid) or (check_single and single_set.has(nid)): return false
	return true


## Exact 5-scalar fast path for `on_stage_up`'s diagram refresh avoiding `Character.from_dict` and
## `StatSheet.build_combat`. Returns `{handled: false}` whenever any uncommon or complex modifier
## (reserved ward, slot overflow, diagram-affecting traits/sets/formations/ways/buffs, negative
## `reserve_eff_pct`, or `bonus_slots` outside cap #17) requires the full fallback path.
## On success returns `{handled: true, changed: bool, diagram: Dictionary}`.
static func refresh_npc_diagram_rec_fast(
	rec: Dictionary, gd: GameData, db: WorldDB, tree: DaoDoTree, elig_meta: Dictionary, dmeta: Array,
	sc: Dictionary, bs_arts: Dictionary, has_bs: bool, bs_overflow: bool,
	gd_slot_risk: Dictionary = {}, tree_slot_flags: Array = []
) -> Dictionary:
	if rec.is_empty() or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)) or (has_bs and bs_overflow):
		return {"handled": false}
	var cfg_c: Dictionary = _diag_fast_cfg(gd)
	if cfg_c.is_empty(): return {"handled": false}
	var eq_arr: Array = _as_a(rec.get("equipped")); var used_ids: Array = []; var arts_by_id: Dictionary = {}; var check_slot_risk: bool = false
	var realm_index: int = int(rec.get("realm_index", 0)); var dao_do_m: Dictionary = _as_d(rec.get("dao_do_masteries")); var tree_nodes: Array = _as_a(rec.get("tree_nodes"))
	if not eq_arr.is_empty():
		if has_bs:
			var seen := {}
			for raw_id in eq_arr:
				var iid: String = raw_id if raw_id is String else str(raw_id)
				if seen.has(iid): return {"handled": false}
				seen[iid] = true
				if bs_arts.has(iid): used_ids.append(iid)
			arts_by_id = bs_arts
		else:
			var bs: Dictionary = _collect_base_slots_checked(eq_arr, _as_d(rec.get("equip_slots")), gd, db, sc)
			if not bool(bs.get("ok", false)): return {"handled": false}
			var extra_count: int = int(bs["extra_count"])
			if extra_count > 0:
				if not _check_clean_extra_slots(extra_count, realm_index, sc, cfg_c, gd_slot_risk, tree_slot_flags, dao_do_m, tree_nodes):
					return {"handled": false}
				check_slot_risk = true
			used_ids = bs["used_ids"] as Array; arts_by_id = bs["arts"] as Dictionary
	var lcd: Dictionary = _as_d(rec.get("linh_can")); var sk_v: Variant = rec.get("skills")
	var tp_v: Variant = (sk_v as Dictionary).get("tran_phap") if sk_v is Dictionary else null
	var tp_lv: int = int((tp_v as Dictionary).get("level", 0)) if tp_v is Dictionary else 0
	return _eval_npc_diagram_core(
		cfg_c, false, _as_d(rec.get("diagram")), realm_index,
		_s(rec.get("sect_id")), _s(rec.get("sect_rank")), tp_lv,
		_s(rec.get("main_tech")), _s(rec.get("second_tech")), _as_a(rec.get("aux_tech"), ["", ""]),
		_as_d(rec.get("techniques")), _as_d(lcd.get("elements")), _as_d(lcd.get("variants")), _as_d(lcd.get("road")),
		tree_nodes, _as_a(rec.get("capabilities")), _as_d(rec.get("npc_traits")), dao_do_m,
		_as_a(rec.get("perks")), bool(rec.get("has_edge", false)), _as_d(rec.get("side_tree_ranks")), _as_d(rec.get("way_nodes_open")), rec.get("formations", null),
		_as_a(rec.get("tie_rows")), _as_a(rec.get("tribulation_buffs")), _as_a(rec.get("quest_boons")), _as_a(rec.get("interaction_buffs", rec.get("season_buffs"))),
		used_ids, arts_by_id, check_slot_risk, gd, db, tree, elig_meta, dmeta
	)


## Exact 5-scalar fast path for `create_person`'s diagram selection on clean `realm == 0` newborns
## when `skip_power` is true, avoiding `StatSheet.build_combat`. Returns `{handled: false}` whenever
## any reserved ward, potential slot overflow, or diagram-affecting modifier requires the full sheet.
## On success returns `{handled: true, changed: bool, diagram: Dictionary}`.
static func select_npc_diagram_or_sheet_fast(
	c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, elig_meta: Dictionary, dmeta: Array,
	sc: Dictionary, gd_slot_risk: Dictionary, tree_slot_flags: Array
) -> Dictionary:
	if c == null or c.is_beast or c.is_player or c.realm_index != 0 or c.linh_can == null: return {"handled": false}
	var cfg_c: Dictionary = _diag_fast_cfg(gd)
	if cfg_c.is_empty(): return {"handled": false}
	var used_ids: Array = []; var arts_by_id: Dictionary = {}; var check_slot_risk: bool = false
	if not c.equipped.is_empty():
		var bs: Dictionary = _collect_base_slots_checked(c.equipped, c.equip_slots, gd, db, sc)
		if not bool(bs.get("ok", false)): return {"handled": false}
		var extra_count: int = int(bs["extra_count"])
		if extra_count > 0:
			if not _check_clean_extra_slots(extra_count, c.realm_index, sc, cfg_c, gd_slot_risk, tree_slot_flags, c.dao_do_masteries, c.tree_nodes):
				return {"handled": false}
			check_slot_risk = true
		used_ids = bs["used_ids"] as Array; arts_by_id = bs["arts"] as Dictionary
	return _eval_npc_diagram_core(
		cfg_c, true, {}, c.realm_index, c.sect_id, c.sect_rank, c.skill_level("tran_phap"),
		c.main_tech, c.second_tech, c.aux_tech, c.techniques,
		c.linh_can.elements, c.linh_can.variants, c.linh_can.road,
		c.tree_nodes, c.capabilities, c.npc_traits, c.dao_do_masteries,
		c.perks, c.has_edge, c.side_tree_ranks, c.way_nodes_open, c.formations,
		c.tie_rows, c.tribulation_buffs, c.quest_boons, c.interaction_buffs,
		used_ids, arts_by_id, check_slot_risk, gd, db, tree, elig_meta, dmeta
	)


## Batched stage-up driver for [method BuildGenerator.on_stage_up_batch]:
## Phase 1 runs exact per-NPC pre-alloc mutations in order, Phase 2 executes a single
## C++17 `allocate_stage_ups_batch` crossing, and Phase 3 applies CSR slices and runs
## exact post-alloc hooks (falling back per-NPC cleanly if native batch is disabled or fails).
static func on_stage_up_batch(
	bg: Variant,
	recs: Array,
	game_seed: String,
	now_season: int,
	update_power: bool,
	budget_ms_override: float,
	use_nat: bool,
	sc_s: Dictionary,
	be_box: Array
) -> Array:
	var n: int = recs.size()
	var out: Array = []
	out.resize(n)
	if not use_nat:
		for i in n:
			var rec_v: Variant = recs[i]
			var rec_fb: Dictionary = rec_v as Dictionary if rec_v is Dictionary else {}
			var pid_fb: String = str(rec_fb.get("id", "")) if not rec_fb.is_empty() else ""
			out[i] = bg.on_stage_up(pid_fb, game_seed, now_season, update_power, budget_ms_override, rec_v)
		return out
	var grow_seed: String = str(bg._resolve_grow_seed(game_seed))
	var ngraph: RefCounted = bg._native_graph
	var ncfg: RefCounted = bg._native_cfg
	var has_node_prof: bool = (
		ngraph != null
		and ngraph.has_method(&"has_node_profile_meta")
		and bool(ngraph.call(&"has_node_profile_meta"))
	)
	var auto_prof: bool = (
		has_node_prof
		and ncfg != null
		and ncfg.has_method(&"has_profile_meta_packed")
		and bool(ncfg.call(&"has_profile_meta_packed"))
	)
	var auto_focus: bool = (
		has_node_prof
		and ncfg != null
		and ncfg.has_method(&"has_archetype_focus_packed")
		and bool(ncfg.call(&"has_archetype_focus_packed"))
	)
	var b_recs: Array = []
	var b_tp := PackedInt32Array()
	var b_foc: Array = []
	var b_prof: Array = []
	var b_meta: Array = []
	var immediate: Array = []
	var dup_fb: Array = []
	var seen_pids: Dictionary = {}
	for i in n:
		var rec_v: Variant = recs[i]
		if not (rec_v is Dictionary):
			out[i] = {"ok": false}
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("id", ""))
		if (
			pid == ""
			or not bool(rec.get("alive", true))
			or bool(rec.get("is_player", false))
			or bool(rec.get("is_beast", false))
		):
			out[i] = {"ok": false}
			continue
		if seen_pids.has(pid):
			dup_fb.append([i, pid, rec])
			continue
		seen_pids[pid] = true
		if not (
			rec.has("linh_can")
			and rec.has("tree_nodes")
			and rec.has("capabilities")
			and rec.has("techniques")
			and rec.has("tree_baseline")
		):
			out[i] = bg.on_stage_up(pid, game_seed, now_season, update_power, budget_ms_override, rec)
			continue
		var pre: Array = bg._su_pre(rec, now_season, sc_s)
		var new_tp: int = int(pre[3])
		if new_tp > 0 and bool(pre[7]):
			rec["tree_points"] = new_tp
			b_recs.append(rec)
			b_tp.append(new_tp)
			if not auto_focus:
				b_foc.append(bg._focus_packed_of_rec(rec))
			if not auto_prof:
				b_prof.append(bg._build_alloc_profile_from_rec(rec))
			b_meta.append([i, pid, rec, pre])
		else:
			rec["tree_points"] = new_tp
			immediate.append([i, pid, rec, pre])
	if not b_recs.is_empty():
		var items_tbl: Dictionary = (
			(bg._db as WorldDB).table_view("items") if (auto_prof and bg._db != null) else {}
		)
		var res: Dictionary = NativeDaoDoAllocator.allocate_stage_ups_batch_packed(
			bg._native_core,
			ngraph,
			ncfg,
			b_recs,
			b_tp,
			b_foc,
			b_prof,
			grow_seed,
			budget_ms_override,
			items_tbl,
			true
		)
		var use_batch: bool = not res.is_empty()
		var oo := PackedInt32Array()
		var onodes := PackedInt32Array()
		var co := PackedInt32Array()
		var ncaps := PackedInt32Array()
		var road_idx := PackedInt32Array()
		var road_finals: Array = []
		var be_arr := PackedByteArray()
		var ok_arr := PackedByteArray()
		var road_cur: int = 0
		if use_batch:
			oo = res["opened_offsets"] as PackedInt32Array
			onodes = res["opened_nodes"] as PackedInt32Array
			co = res["caps_offsets"] as PackedInt32Array
			ncaps = res["new_caps"] as PackedInt32Array
			road_idx = res["road_npc_indices"] as PackedInt32Array
			road_finals = res["road_finals"] as Array
			be_arr = res["budget_exceeded"] as PackedByteArray
			ok_arr = res["ok"] as PackedByteArray
		var road_n: int = road_idx.size()
		var gd_ref: GameData = bg._gd
		var be_hits: int = 0
		for bi in b_meta.size():
			var meta: Array = b_meta[bi] as Array
			var out_i: int = int(meta[0])
			var pid_b: String = str(meta[1])
			var rec_b: Dictionary = meta[2] as Dictionary
			var pre_b: Array = meta[3] as Array
			var rf: Dictionary = {}
			if use_batch and road_cur < road_n and road_idx[road_cur] == bi:
				rf = road_finals[road_cur] as Dictionary
				road_cur += 1
			var alloc_ok: bool = false
			if use_batch and ok_arr[bi] != 0:
				NativeDaoDoAllocator.apply_stage_up_batch_slice(
					rec_b, gd_ref, int(pre_b[3]), bi, oo, onodes, co, ncaps, rf
				)
				if be_arr[bi] != 0:
					be_hits += 1
				alloc_ok = true
			else:
				alloc_ok = bool(bg._su_alloc_one(
					rec_b, pid_b, grow_seed, int(pre_b[0]), int(pre_b[1]), int(pre_b[3]), int(pre_b[2]), budget_ms_override
				))
			if alloc_ok:
				out[out_i] = bg._su_post(rec_b, pid_b, now_season, update_power, sc_s, pre_b)
			else:
				out[out_i] = bg._su_gd_fallback(
					rec_b, pid_b, game_seed, now_season, update_power, budget_ms_override, bool(pre_b[11]), bool(pre_b[12])
				)
		if be_hits > 0:
			be_box[0] = int(be_box[0]) + be_hits
	for im in immediate:
		var ima: Array = im as Array
		out[int(ima[0])] = bg._su_post(ima[2] as Dictionary, str(ima[1]), now_season, update_power, sc_s, ima[3] as Array)
	for fb in dup_fb:
		var fba: Array = fb as Array
		out[int(fba[0])] = bg.on_stage_up(str(fba[1]), game_seed, now_season, update_power, budget_ms_override, fba[2])
	return out


## Zero-clone serializer mirroring [method Character.to_dict] for a freshly constructed
## non-player, non-beast `realm_index == 0` newborn (keeps `techniques.duplicate(true)` for item-table isolation).
static func newborn_to_dict(c: Character) -> Dictionary:
	var lc: LinhCan = c.linh_can
	var d := {
		"id": c.id, "name": c.name, "gender": c.gender, "age": c.age, "alive": c.alive, "is_player": false,
		"archetype": c.archetype, "npc_traits": c.npc_traits, "diagram": c.diagram, "is_beast": false,
		"thien_phu": c.thien_phu,
		"linh_can": {"elements": lc.elements, "variants": lc.variants, "road": lc.road, "rolled": lc.rolled, "declined": lc.declined},
		"realm_index": c.realm_index, "stage": c.stage, "level": c.level, "level_peak": c.level_peak,
		"vitality": c.vitality, "linh_thach": c.linh_thach, "techniques": c.techniques.duplicate(true),
		"main_tech": c.main_tech, "aux_tech": c.aux_tech, "second_tech": c.second_tech,
		"equipped": c.equipped, "equip_slots": c.equip_slots, "tree_nodes": c.tree_nodes,
		"tree_points": c.tree_points, "tree_baseline": c.tree_baseline, "capabilities": c.capabilities,
		"natal_item_id": "", "natal_paused": c.natal_paused,
		"natal_base_seasons": maxi(0, c.natal_base_seasons), "natal_anchor_season": c.natal_anchor_season,
		"skills": c.skills, "bt_fate": c.bt_fate, "sect_id": c.sect_id, "sect_rank": c.sect_rank,
		"location_id": c.location_id, "home_id": c.home_id, "master_id": c.master_id, "parent_id": c.parent_id,
		"attitude": c.attitude,
		"talisman_pouch": [] if c.talisman_pouch.is_empty() else Character.normalize_talisman_pouch(c.talisman_pouch),
	}
	if not c.diagram.is_empty():
		d["diagram_preset_foreseen"] = {}; d["diagram_preset_ambush"] = {}
	if not c.perks.is_empty(): d["perks"] = c.perks
	if c.background != "": d["background"] = c.background
	if c.ever_joined_sect != (c.sect_id != ""): d["ever_joined_sect"] = c.ever_joined_sect
	return d


## Writes `#24`-owned build fields from a throwaway [Character] [param c] onto [param rec]
## without redundant `.duplicate()` calls (keeps `techniques.duplicate(true)` for item-table isolation).
static func write_build_fields_consume(rec: Dictionary, c: Character) -> void:
	rec["level"] = c.level; rec["level_peak"] = c.level_peak
	rec["tree_nodes"] = c.tree_nodes; rec["tree_points"] = c.tree_points; rec["tree_baseline"] = c.tree_baseline
	if not c.dao_do_masteries.is_empty(): rec["dao_do_masteries"] = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	elif rec.has("dao_do_masteries"): rec.erase("dao_do_masteries")
	if not c.ways_unlocked.is_empty() or rec.has("ways_unlocked"): rec["ways_unlocked"] = Character.normalize_ways_unlocked(c.ways_unlocked)
	if not c.way_nodes_open.is_empty() or rec.has("way_nodes_open"): rec["way_nodes_open"] = Character.normalize_way_nodes_open(c.way_nodes_open)
	if c.canonical_dao != "" or rec.has("canonical_dao"): rec["canonical_dao"] = c.canonical_dao
	if c.dao_facet != "" or rec.has("dao_facet"): rec["dao_facet"] = c.dao_facet
	if not c.scripted_dao.is_empty() or rec.has("scripted_dao"): rec["scripted_dao"] = Character.normalize_scripted_dao(c.scripted_dao)
	rec["capabilities"] = c.capabilities
	var lc: LinhCan = c.linh_can
	rec["linh_can"] = {"elements": lc.elements, "variants": lc.variants, "road": lc.road, "rolled": lc.rolled, "declined": lc.declined}
	rec["techniques"] = c.techniques.duplicate(true)
	rec["main_tech"] = c.main_tech; rec["second_tech"] = c.second_tech; rec["aux_tech"] = c.aux_tech
	rec["equipped"] = c.equipped; rec["equip_slots"] = c.equip_slots; rec["skills"] = c.skills
	rec["natal_item_id"] = c.natal_item_id; rec["natal_base_seasons"] = maxi(0, c.natal_base_seasons)
	rec["natal_anchor_season"] = c.natal_anchor_season; rec["natal_paused"] = c.natal_paused
	rec["diagram"] = c.diagram
	rec["talisman_pouch"] = [] if c.talisman_pouch.is_empty() else Character.normalize_talisman_pouch(c.talisman_pouch)
