class_name DaoDoMastery
extends RefCounted
## Đạo Đồ Cluster Mastery (Tinh Thông Đạo Cụm): secondary progression axis over the frozen v5

## DataRegistry file key (`assets/data/dao_do_masteries.json`).
const DATA_FILE := "dao_do_masteries"
## Default cumulative Mastery Point budget by peak realm index (R0..R4).
const DEFAULT_BUDGET_BY_REALM := [0, 1, 2, 4, 8]
## Default NPC Mastery Point budget cap by realm index when `npc_use` is enabled.
const DEFAULT_NPC_BUDGET_BY_REALM := [0, 0, 1, 2, 3]
## Canonical 19 Cluster Mastery group IDs (covers all 863 non-keystone clusters in dao_do_map.json).
const VALID_GROUPS := [
	"fire_offense",
	"water_ice",
	"wood_wind",
	"earth_weight",
	"metal_blade",
	"variant_chaos",
	"crit_precision",
	"art_tempo",
	"penetration",
	"ailment_curse",
	"vitality_regen",
	"linh_luc_flow",
	"guard_ward",
	"evasion_shadow",
	"soul_mind",
	"companion",
	"formation_alchemy",
	"cult_breakthrough",
	"cult_talents",
]

const _MAX_CACHE: int = 64

static var _cache_mutex: Mutex = Mutex.new()
## tree.get_instance_id() -> {nodes, node_count, cluster_nodes, cluster_notables, cluster_group, non_keystone_clusters, keystone_clusters}
static var _tree_cache: Dictionary = {}
static var _last_tree_id: int = 0
static var _last_tree_idx: Dictionary = {}
## gd.get_instance_id() -> {src, groups, options_by_id, option_group_by_id, options_by_group}
static var _gd_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_gd_cat: Dictionary = {}


## Clears internal tree and GameData caches (useful for isolated tests).
static func clear_cache() -> void:
	_cache_mutex.lock()
	_tree_cache.clear()
	_last_tree_id = 0
	_last_tree_idx = {}
	_gd_cache.clear()
	_last_gd_id = 0
	_last_gd_cat = {}
	_cache_mutex.unlock()


## Returns the `dao_do_masteries.json` root dictionary from [param gd], or `{}` if absent.
static func data(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	return gd.dao_do_masteries()


## Returns the cumulative Mastery Point budget array by peak realm (default `[0, 1, 2, 4, 8]`).
static func budget_by_realm(gd: GameData) -> Array:
	var d: Dictionary = data(gd)
	var raw: Variant = d.get("budget_by_realm", null)
	if raw is Array and not (raw as Array).is_empty():
		return raw as Array
	return DEFAULT_BUDGET_BY_REALM


## True if paid/configured mastery reallocation is enabled in `dao_do_masteries.json` (default `false`).
static func allow_reallocate(gd: GameData) -> bool:
	return bool(data(gd).get("allow_reallocate", false))


## Returns the Linh Thạch fee to reallocate one Cluster Mastery at [param c]'s realm (`burn_respec`).
static func reallocate_cost_lt(c: Character, gd: GameData) -> int:
	if c == null or gd == null:
		return 0
	var arr: Variant = data(gd).get("reallocate_cost_lt_by_realm", null)
	if not (arr is Array) or (arr as Array).is_empty():
		return 0
	var costs: Array = arr as Array
	var r: int = clampi(int(c.realm_index), 0, costs.size() - 1)
	return maxi(0, int(costs[r]))


## True if NPC builds are allowed to allocate Cluster Masteries (default `false` to protect R4 ladder headroom).
static func npc_use(gd: GameData) -> bool:
	return bool(data(gd).get("npc_use", false))


## Returns the NPC Mastery Point budget array by realm when `npc_use` is enabled.
static func npc_budget_by_realm(gd: GameData) -> Array:
	var d: Dictionary = data(gd)
	var raw: Variant = d.get("npc_budget_by_realm", null)
	if raw is Array and not (raw as Array).is_empty():
		return raw as Array
	return DEFAULT_NPC_BUDGET_BY_REALM


## Returns the `groups` dictionary from `dao_do_masteries.json`, or `{}` if absent.
static func groups(gd: GameData) -> Dictionary:
	return _catalog_for(gd)["groups"] as Dictionary


## Returns one Mastery group definition by [param group_id], or `{}` if unknown.
static func group(gd: GameData, group_id: String) -> Dictionary:
	if group_id == "":
		return {}
	var gmap: Dictionary = groups(gd)
	var v: Variant = gmap.get(group_id, null)
	return v as Dictionary if v is Dictionary else {}


## Returns the Array of option dictionaries for [param group_id], or `[]`.
static func group_options(gd: GameData, group_id: String) -> Array:
	if group_id == "":
		return []
	var cat: Dictionary = _catalog_for(gd)
	var by_grp: Dictionary = cat["options_by_group"] as Dictionary
	var v: Variant = by_grp.get(group_id, null)
	return v as Array if v is Array else []


## Returns the option dictionary for [param mastery_id] (with `"group_id"` populated), or `{}` if unknown.
static func option(gd: GameData, mastery_id: String) -> Dictionary:
	if mastery_id == "":
		return {}
	var cat: Dictionary = _catalog_for(gd)
	var by_id: Dictionary = cat["options_by_id"] as Dictionary
	var v: Variant = by_id.get(mastery_id, null)
	return v as Dictionary if v is Dictionary else {}


## Returns the group ID owning [param mastery_id], or `""` if unknown.
static func option_group(gd: GameData, mastery_id: String) -> String:
	if mastery_id == "":
		return ""
	var cat: Dictionary = _catalog_for(gd)
	var grp_by_id: Dictionary = cat["option_group_by_id"] as Dictionary
	return str(grp_by_id.get(mastery_id, ""))


static func _empty_catalog() -> Dictionary:
	return {"src": null, "groups": {}, "options_by_id": {}, "option_group_by_id": {}, "options_by_group": {}}


static func _catalog_for(gd: GameData) -> Dictionary:
	if gd == null:
		return _empty_catalog()
	var src: Dictionary = gd.dao_do_masteries()
	if src.is_empty():
		return _empty_catalog()
	var gid: int = gd.get_instance_id()
	_cache_mutex.lock()
	if (
		gid == _last_gd_id
		and not _last_gd_cat.is_empty()
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
		and is_same(_last_gd_cat.get("src", null), src)
	):
		var fast_cat: Dictionary = _last_gd_cat
		_cache_mutex.unlock()
		return fast_cat
	var existing: Variant = _gd_cache.get(gid, null)
	if existing is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("src", null), src):
			_last_gd_id = gid
			_last_gd_cat = ed
			_cache_mutex.unlock()
			return ed
	_cache_mutex.unlock()
	var grp_raw: Variant = src.get("groups", {})
	var grp_map: Dictionary = grp_raw as Dictionary if grp_raw is Dictionary else {}
	var options_by_id: Dictionary = {}
	var option_group_by_id: Dictionary = {}
	var options_by_group: Dictionary = {}
	for raw_gid in grp_map.keys():
		var group_id: String = str(raw_gid)
		var gd_v: Variant = grp_map[raw_gid]
		if not (gd_v is Dictionary):
			continue
		var gdict: Dictionary = gd_v as Dictionary
		var opts_v: Variant = gdict.get("options", [])
		var grp_list: Array = []
		if opts_v is Array:
			for raw_opt in opts_v as Array:
				if not (raw_opt is Dictionary):
					continue
				var opt_src: Dictionary = raw_opt as Dictionary
				var oid: String = str(opt_src.get("id", "")).strip_edges()
				if oid == "":
					continue
				var wrapped: Dictionary = opt_src.duplicate(false)
				wrapped["id"] = oid
				wrapped["group_id"] = group_id
				options_by_id[oid] = wrapped
				option_group_by_id[oid] = group_id
				grp_list.append(wrapped)
		options_by_group[group_id] = grp_list
	var built := {
		"src": src,
		"groups": grp_map,
		"options_by_id": options_by_id,
		"option_group_by_id": option_group_by_id,
		"options_by_group": options_by_group
	}
	_cache_mutex.lock()
	if _gd_cache.size() >= _MAX_CACHE:
		var dead: Array = []
		for cid in _gd_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_gd_cache.erase(cid)
		if _gd_cache.size() >= _MAX_CACHE:
			_gd_cache.clear()
	_gd_cache[gid] = built
	_last_gd_id = gid
	_last_gd_cat = built
	_cache_mutex.unlock()
	return built


## Returns the deterministic Mastery group ID (one of the 19 groups in [constant VALID_GROUPS])
static func cluster_group(tree: DaoDoTree, cluster_id: int) -> String:
	if tree == null or cluster_id < 0:
		return ""
	var idx: Dictionary = _tree_index_for(tree)
	var cmap: Dictionary = idx["cluster_group"] as Dictionary
	return str(cmap.get(cluster_id, ""))


## Returns sorted notable node IDs belonging to [param cluster_id] in [param tree].
static func cluster_notables(tree: DaoDoTree, cluster_id: int) -> Array[int]:
	var out: Array[int] = []
	if tree == null or cluster_id < 0:
		return out
	var idx: Dictionary = _tree_index_for(tree)
	var nmap: Dictionary = idx["cluster_notables"] as Dictionary
	var v: Variant = nmap.get(cluster_id, null)
	if v is PackedInt32Array:
		for nid in v as PackedInt32Array:
			out.append(int(nid))
	return out


## Returns all sorted node IDs belonging to [param cluster_id] in [param tree].
static func cluster_nodes(tree: DaoDoTree, cluster_id: int) -> Array[int]:
	var out: Array[int] = []
	if tree == null or cluster_id < 0:
		return out
	var idx: Dictionary = _tree_index_for(tree)
	var nmap: Dictionary = idx["cluster_nodes"] as Dictionary
	var v: Variant = nmap.get(cluster_id, null)
	if v is PackedInt32Array:
		for nid in v as PackedInt32Array:
			out.append(int(nid))
	return out


## Returns all non-keystone cluster IDs in [param tree], sorted ascending (863 on v5 map).
static func non_keystone_clusters(tree: DaoDoTree) -> Array[int]:
	var out: Array[int] = []
	if tree == null:
		return out
	var idx: Dictionary = _tree_index_for(tree)
	for cid in idx["non_keystone_clusters"] as PackedInt32Array:
		out.append(int(cid))
	return out


## Returns all keystone cluster IDs in [param tree], sorted ascending (43 on v5 map).
static func keystone_clusters(tree: DaoDoTree) -> Array[int]:
	var out: Array[int] = []
	if tree == null:
		return out
	var idx: Dictionary = _tree_index_for(tree)
	for cid in idx["keystone_clusters"] as PackedInt32Array:
		out.append(int(cid))
	return out


## True iff [param cluster_id] is a valid non-keystone cluster and [param c] (plus optional
static func is_cluster_unlocked(c: Character, tree: DaoDoTree, cluster_id: int, extra_nodes: Array = []) -> bool:
	if c == null or tree == null or cluster_id < 0:
		return false
	if cluster_group(tree, cluster_id) == "":
		return false
	var idx: Dictionary = _tree_index_for(tree)
	var nmap: Dictionary = idx["cluster_notables"] as Dictionary
	var n_v: Variant = nmap.get(cluster_id, null)
	if not (n_v is PackedInt32Array) or (n_v as PackedInt32Array).is_empty():
		return false
	var notables: PackedInt32Array = n_v as PackedInt32Array
	var notable_set: Dictionary = {}
	for nid in notables:
		notable_set[int(nid)] = true
	for a in c.tree_nodes:
		if notable_set.has(int(a)):
			return true
	for b in extra_nodes:
		if notable_set.has(int(b)):
			return true
	return false


## Returns sorted cluster IDs where [param c] (plus optional [param extra_nodes]) has allocated
static func unlocked_clusters(c: Character, tree: DaoDoTree, extra_nodes: Array = []) -> Array[int]:
	var out: Array[int] = []
	if c == null or tree == null:
		return out
	if c.tree_nodes.is_empty() and extra_nodes.is_empty():
		return out
	var idx: Dictionary = _tree_index_for(tree)
	var cmap: Dictionary = idx["cluster_group"] as Dictionary
	var nodes_map: Dictionary = tree.nodes
	var seen: Dictionary = {}
	for a in c.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(a), null)
		if nd_v is Dictionary:
			var nd: Dictionary = nd_v as Dictionary
			if str(nd.get("kind", "")) == "notable" and nd.has("cluster") and nd["cluster"] != null:
				var cid: int = int(nd["cluster"])
				if not seen.has(cid) and str(cmap.get(cid, "")) != "":
					seen[cid] = true
					out.append(cid)
	for b in extra_nodes:
		var nd_v2: Variant = nodes_map.get(int(b), null)
		if nd_v2 is Dictionary:
			var nd2: Dictionary = nd_v2 as Dictionary
			if str(nd2.get("kind", "")) == "notable" and nd2.has("cluster") and nd2["cluster"] != null:
				var cid2: int = int(nd2["cluster"])
				if not seen.has(cid2) and str(cmap.get(cid2, "")) != "":
					seen[cid2] = true
					out.append(cid2)
	if out.size() > 1:
		out.sort()
	return out


static func _tree_index_for(tree: DaoDoTree) -> Dictionary:
	var tid: int = tree.get_instance_id()
	var n_cnt: int = tree.nodes.size()
	_cache_mutex.lock()
	if (
		tid == _last_tree_id
		and not _last_tree_idx.is_empty()
		and is_instance_id_valid(tid)
		and is_same(instance_from_id(tid), tree)
		and is_same(_last_tree_idx.get("nodes", null), tree.nodes)
		and int(_last_tree_idx.get("node_count", -1)) == n_cnt
	):
		var fast_idx: Dictionary = _last_tree_idx
		_cache_mutex.unlock()
		return fast_idx
	var existing: Variant = _tree_cache.get(tid, null)
	if existing is Dictionary and is_instance_id_valid(tid) and is_same(instance_from_id(tid), tree):
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("nodes", null), tree.nodes) and int(ed.get("node_count", -1)) == n_cnt:
			_last_tree_id = tid
			_last_tree_idx = ed
			_cache_mutex.unlock()
			return ed
	_cache_mutex.unlock()
	var by_cluster: Dictionary = {}
	for raw_id in tree.nodes:
		var nd_v: Variant = tree.nodes[raw_id]
		if not (nd_v is Dictionary):
			continue
		var nd: Dictionary = nd_v as Dictionary
		if not nd.has("cluster") or nd["cluster"] == null:
			continue
		var cid: int = int(nd["cluster"])
		if cid < 0:
			continue
		if not by_cluster.has(cid):
			by_cluster[cid] = []
		(by_cluster[cid] as Array).append(nd)
	var cids: Array = by_cluster.keys()
	cids.sort()
	var c_nodes: Dictionary = {}
	var c_notables: Dictionary = {}
	var c_group: Dictionary = {}
	var non_ks := PackedInt32Array()
	var ks := PackedInt32Array()
	for raw_cid in cids:
		var cid: int = int(raw_cid)
		var ns: Array = by_cluster[cid] as Array
		ns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("id", 0)) < int(b.get("id", 0)))
		var all_ids := PackedInt32Array()
		var not_ids := PackedInt32Array()
		var is_keystone_only: bool = true
		for raw_nd in ns:
			var nd: Dictionary = raw_nd as Dictionary
			var nid: int = int(nd.get("id", -1))
			var kind: String = str(nd.get("kind", ""))
			all_ids.append(nid)
			if kind == "notable":
				not_ids.append(nid)
			if kind != "keystone":
				is_keystone_only = false
		c_nodes[cid] = all_ids
		c_notables[cid] = not_ids
		if is_keystone_only or not_ids.is_empty():
			c_group[cid] = ""
			if is_keystone_only:
				ks.append(cid)
		else:
			var gid: String = _classify_cluster_nodes(ns)
			c_group[cid] = gid
			if gid != "":
				non_ks.append(cid)
	var built := {
		"nodes": tree.nodes,
		"node_count": n_cnt,
		"cluster_nodes": c_nodes,
		"cluster_notables": c_notables,
		"cluster_group": c_group,
		"non_keystone_clusters": non_ks,
		"keystone_clusters": ks,
	}
	_cache_mutex.lock()
	if _tree_cache.size() >= _MAX_CACHE:
		var dead: Array = []
		for k_id in _tree_cache:
			if not is_instance_id_valid(int(k_id)):
				dead.append(k_id)
		for k_id in dead:
			_tree_cache.erase(k_id)
		if _tree_cache.size() >= _MAX_CACHE:
			_tree_cache.clear()
	_tree_cache[tid] = built
	_last_tree_id = tid
	_last_tree_idx = built
	_cache_mutex.unlock()
	return built


static func _classify_cluster_nodes(ns: Array) -> String:
	var w_stat: Dictionary = {}
	var areas: Dictionary = {}
	var offense_groups: Dictionary = {}
	for raw_nd in ns:
		var nd: Dictionary = raw_nd as Dictionary
		var area: String = str(nd.get("area", "exact"))
		areas[area] = int(areas.get(area, 0)) + 1
		var mods_v: Variant = nd.get("mods", null)
		if not (mods_v is Array):
			continue
		for raw_m in mods_v as Array:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			var st: String = str(m.get("stat", ""))
			if st == "":
				continue
			var w: float = float(m.get("w", 1.0))
			w_stat[st] = float(w_stat.get(st, 0.0)) + w
			if st == "attack_pct" or st == "convert_pct":
				var sc_v: Variant = m.get("scope", null)
				if sc_v is Array and not (sc_v as Array).is_empty():
					var og: String = _offense_group_from_scope(sc_v as Array)
					if og != "":
						offense_groups[og] = float(offense_groups.get(og, 0.0)) + w
	if w_stat.is_empty():
		return ""
	var dom_stat: String = ""
	var best_w: float = -1.0
	for st_k in w_stat:
		var wv: float = float(w_stat[st_k])
		if wv > best_w + 1e-9:
			best_w = wv
			dom_stat = str(st_k)
	var dom_area: String = "exact"
	var best_a: int = -1
	for a_k in areas:
		var ac: int = int(areas[a_k])
		if ac > best_a:
			best_a = ac
			dom_area = str(a_k)
	if dom_stat == "attack_pct" or dom_stat == "convert_pct":
		if not offense_groups.is_empty():
			var best_og: String = ""
			var best_ow: float = -1.0
			for og_k in offense_groups:
				var ow: float = float(offense_groups[og_k])
				if ow > best_ow + 1e-9:
					best_ow = ow
					best_og = str(og_k)
			if best_og != "":
				return best_og
		return _offense_group_from_area(dom_area)
	match dom_stat:
		"artifact_power_pct", "artifact_defense_pct", "artifact_attack_pct", "refining_success":
			return "metal_blade"
		"crit_chance_pct", "crit_damage_pct", "accuracy_pct":
			return "crit_precision"
		"art_speed_pct", "basic_speed_pct", "art_cost_pct", "reserve_eff_pct":
			return "art_tempo"
		"resist_pen_pct", "pierce_pct":
			return "penetration"
		"stack_effect_pct", "stack_duration_pct", "status_duration_pct", "curse_effect_pct":
			return "ailment_curse"
		"khi_huyet_pct", "health_regen_pct", "health_regen_inc_pct", "healing_pct", "healing_taken_pct":
			return "vitality_regen"
		"linh_luc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct", "linh_luc_on_hit_pct", "linh_luc_on_crit_pct", "leech_linh_luc_pct":
			return "linh_luc_flow"
		"block_rating", "defense_pct", "ward_efficiency_pct", "ward_bill_pct", "body_shield_pct", "resist_pct":
			return "guard_ward"
		"evade_pct", "stealth", "escape_pct", "travel_speed_pct":
			return "evasion_shadow"
		"soul_res_pct", "x_soul", "than_thuc_pct", "tam_ma_resist_pct", "status_resist_pct", "timer_resist_pct":
			return "soul_mind"
		"companion_power_pct", "companion_health_pct", "companion_speed_pct":
			return "companion"
		"formation_power_pct", "pill_effect_pct", "alchemy_success", "dan_doc_resist_pct", "dan_doc_decay", "herb_growth_pct":
			return "formation_alchemy"
		"cultivation_speed_pct", "breakthrough_chance", "lifespan_pct", "co_duyen_pct", "mission_income_pct", "qi_deviation_pct", "density_bonus":
			return "cult_breakthrough"
		"than_hon", "can_cot", "ngo_tinh", "dao_tam", "khi_van", "mi_luc":
			return "cult_talents"
		"element_affinity_pct":
			return _offense_group_from_area(dom_area)
		_:
			return _offense_group_from_area(dom_area)


static func _offense_group_from_scope(scope: Array) -> String:
	for s_v in scope:
		var s: String = str(s_v)
		if s == "over_time" or s == "poison" or s == "burn":
			return "ailment_curse"
	for s_v in scope:
		if str(s_v) == "companion":
			return "companion"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "formation" or s == "talisman":
			return "formation_alchemy"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "hoa" or s == "fire" or s == "physical>fire":
			return "fire_offense"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "thuy" or s == "bang" or s == "cold":
			return "water_ice"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "moc" or s == "phong":
			return "wood_wind"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "tho" or s == "slow":
			return "earth_weight"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "kim" or s == "sword" or s == "physical":
			return "metal_blade"
	for s_v in scope:
		var s: String = str(s_v)
		if s == "loi" or s == "lightning" or s == "light" or s == "chaos":
			return "variant_chaos"
	return ""


static func _offense_group_from_area(area: String) -> String:
	match area:
		"el:hoa", "border:moc:hoa":
			return "fire_offense"
		"el:thuy", "border:kim:thuy":
			return "water_ice"
		"el:moc", "border:thuy:moc", "var:phong":
			return "wood_wind"
		"el:tho", "border:hoa:tho":
			return "earth_weight"
		"el:kim", "border:tho:kim":
			return "metal_blade"
		_:
			return "variant_chaos"


## Returns the peak realm index derived monotonically from `c.level_peak`.
static func peak_realm(c: Character, gd: GameData) -> int:
	if c == null:
		return 0
	if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
		var lv: int = maxi(1, c.level_peak)
		return Ladder.realm_of_level(gd, lv)
	return maxi(0, c.realm_index)


## Total Mastery Points earned by [param c] from `c.level_peak` (`budget_by_realm[peak_realm]`),
## plus any granted [member Character.bonus_mastery_points].
static func points_total(c: Character, gd: GameData) -> int:
	if c == null:
		return 0
	var curve: Array = budget_by_realm(gd)
	if curve.is_empty():
		return 0
	var pr: int = clampi(peak_realm(c, gd), 0, curve.size() - 1)
	var base_pts: int = maxi(0, int(curve[pr]))
	var bonus: int = maxi(0, int(c.bonus_mastery_points))
	return base_pts + bonus


## Total Mastery Points spent by [param c].
static func points_spent(c: Character) -> int:
	if c == null:
		return 0
	return c.dao_do_masteries.size()


## Unspent Mastery Points available to [param c].
static func points_unspent(c: Character, gd: GameData) -> int:
	if c == null:
		return 0
	return maxi(0, points_total(c, gd) - points_spent(c))


## Returns a set `{mastery_id: cluster_id_int}` of mastery options already allocated (and optionally
static func taken_mastery_ids(
	c: Character, exclude_cluster_id: int = -1, pending_masteries: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	var ex_key: String = str(exclude_cluster_id) if exclude_cluster_id >= 0 else ""
	if c != null:
		for k in c.dao_do_masteries:
			var ks: String = str(k)
			if ex_key != "" and ks == ex_key:
				continue
			var mid: String = str(c.dao_do_masteries[k]).strip_edges()
			if mid != "":
				out[mid] = ks.to_int() if ks.is_valid_int() else -1
	for pk in pending_masteries:
		var pks: String = str(pk)
		if ex_key != "" and pks == ex_key:
			continue
		var pmid: String = str(pending_masteries[pk]).strip_edges()
		if pmid != "":
			out[pmid] = pks.to_int() if pks.is_valid_int() else -1
	return out


static func _alloc_res(ok: bool, reason: String, code: String, gid: String = "", opt: Dictionary = {}) -> Dictionary:
	return {"ok": ok, "reason": reason, "reason_code": code, "group_id": gid, "option": opt}


static func _val_err(msg: String, code: String, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"ok": false, "reason": msg, "reason_code": code, "lines": [msg]}
	for k in extra:
		out[k] = extra[k]
	return out


## Validates allocating [param mastery_id] on [param cluster_id] for [param c]. Returns `{ok, reason, reason_code, group_id, option}`.
static func can_allocate(
	c: Character,
	gd: GameData,
	tree: DaoDoTree,
	cluster_id: int,
	mastery_id: String,
	simulated_masteries: Variant = null,
	extra_nodes: Array = []
) -> Dictionary:
	if c == null or gd == null or tree == null:
		return _alloc_res(false, "Missing character, game data, or Đạo Đồ tree.", "missing_context")
	if data(gd).is_empty():
		return _alloc_res(false, "Cluster Mastery catalog is not loaded.", "catalog_missing")
	if cluster_id < 0:
		return _alloc_res(false, "Invalid cluster id %d." % cluster_id, "invalid_cluster")
	var gid: String = cluster_group(tree, cluster_id)
	if gid == "":
		return _alloc_res(false, "Cluster #%d does not support Cluster Mastery." % cluster_id, "invalid_cluster")
	var mid: String = mastery_id.strip_edges()
	if mid == "":
		return _alloc_res(false, "Mastery id cannot be empty.", "invalid_option", gid)
	var opt: Dictionary = option(gd, mid)
	if opt.is_empty():
		return _alloc_res(false, "Unknown Mastery option '%s'." % mid, "invalid_option", gid)
	var opt_gid: String = str(opt.get("group_id", ""))
	if opt_gid != gid:
		return _alloc_res(
			false,
			"Mastery '%s' belongs to group '%s', not cluster #%d's group '%s'." % [mid, opt_gid, cluster_id, gid],
			"group_mismatch",
			gid,
			opt
		)
	var cur: Dictionary = simulated_masteries as Dictionary if simulated_masteries is Dictionary else c.dao_do_masteries
	var ckey: String = str(cluster_id)
	var already_allocated: bool = cur.has(ckey)
	if already_allocated:
		if not allow_reallocate(gd):
			return _alloc_res(
				false,
				"Cluster #%d already has a Mastery allocated." % cluster_id,
				"cluster_already_allocated",
				gid,
				opt
			)
		if str(cur[ckey]) == mid:
			return _alloc_res(
				false, "Cluster #%d already holds Mastery '%s'." % [cluster_id, mid], "already_chosen", gid, opt
			)
	if not is_cluster_unlocked(c, tree, cluster_id, extra_nodes):
		return _alloc_res(
			false,
			"Allocate at least one notable in cluster #%d to unlock its Mastery." % cluster_id,
			"cluster_locked",
			gid,
			opt
		)
	if not already_allocated:
		var total_pts: int = points_total(c, gd)
		if cur.size() >= total_pts:
			return _alloc_res(
				false,
				"Not enough Mastery Points (%d / %d spent)." % [cur.size(), total_pts],
				"insufficient_points",
				gid,
				opt
			)
	for k in cur:
		var ks: String = str(k)
		if ks != ckey and str(cur[k]) == mid:
			return _alloc_res(
				false,
				"Mastery '%s' is already taken in cluster #%s." % [str(opt.get("name", mid)), ks],
				"already_taken_globally",
				gid,
				opt
			)
	return _alloc_res(true, "", "", gid, opt)


## Validates an all-or-nothing batch of mastery picks (`Array` of `{cluster_id, mastery_id}` or `Dictionary` mapping `cluster_id -> mastery_id`).
static func validate_allocations(c: Character, gd: GameData, tree: DaoDoTree, picks: Variant) -> Dictionary:
	if c == null or gd == null or tree == null:
		return _val_err("Missing character, game data, or Đạo Đồ tree.", "missing_context")
	var norm_picks: Array = []
	if picks is Dictionary:
		var pd: Dictionary = picks as Dictionary
		var pkeys: Array = pd.keys()
		pkeys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for raw_k in pkeys:
			var cid: int = _parse_cluster_id(raw_k)
			if cid < 0:
				return _val_err("Invalid cluster id '%s'." % str(raw_k), "invalid_cluster")
			var mv: Variant = pd[raw_k]
			if not (mv is String):
				return _val_err("Mastery id for cluster #%d must be a String." % cid, "invalid_option")
			norm_picks.append({"cluster_id": cid, "mastery_id": (mv as String).strip_edges()})
	elif picks is Array:
		for raw_item in picks as Array:
			if not (raw_item is Dictionary):
				return _val_err("Each mastery pick must be a Dictionary {cluster_id, mastery_id}.", "invalid_pick")
			var item: Dictionary = raw_item as Dictionary
			var raw_cid: Variant = item.get("cluster_id", item.get("cluster", null))
			var cid: int = _parse_cluster_id(raw_cid)
			if cid < 0:
				return _val_err("Invalid cluster id '%s' in mastery pick." % str(raw_cid), "invalid_cluster")
			var raw_mid: Variant = item.get("mastery_id", item.get("id", null))
			if not (raw_mid is String):
				return _val_err("Mastery id for cluster #%d must be a String." % cid, "invalid_option")
			norm_picks.append({"cluster_id": cid, "mastery_id": (raw_mid as String).strip_edges()})
	else:
		return _val_err("Mastery picks must be an Array or Dictionary.", "invalid_pick")
	if norm_picks.is_empty():
		return _val_err("No Cluster Mastery picks specified.", "empty_picks")
	var sim: Dictionary = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	var batch_clusters: Dictionary = {}
	var spent: int = 0
	var reallocated_count: int = 0
	var steps: Array = []
	for p in norm_picks:
		var pd_i: Dictionary = p as Dictionary
		var cid: int = int(pd_i["cluster_id"])
		var mid: String = str(pd_i["mastery_id"])
		var ckey: String = str(cid)
		if batch_clusters.has(ckey):
			return _val_err(
				"Duplicate mastery pick for cluster #%d in the same batch." % cid,
				"duplicate_cluster_in_batch",
				{"failed_cluster_id": cid}
			)
		var chk: Dictionary = can_allocate(c, gd, tree, cid, mid, sim)
		if not bool(chk.get("ok", false)):
			return _val_err(
				str(chk.get("reason", "Invalid mastery pick.")),
				str(chk.get("reason_code", "invalid_pick")),
				{"failed_cluster_id": cid, "failed_mastery_id": mid}
			)
		batch_clusters[ckey] = true
		var is_reallocate: bool = sim.has(ckey)
		if not is_reallocate:
			spent += 1
		else:
			reallocated_count += 1
		sim[ckey] = mid
		var opt: Dictionary = chk["option"] as Dictionary
		steps.append(
			{
				"cluster_id": cid,
				"group_id": str(chk.get("group_id", "")),
				"mastery_id": mid,
				"name": str(opt.get("name", mid)),
				"reallocated": is_reallocate
			}
		)
	var reallocate_fee_lt: int = reallocated_count * reallocate_cost_lt(c, gd)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"spent": spent,
		"reallocated_count": reallocated_count,
		"reallocate_fee_lt": reallocate_fee_lt,
		"steps": steps,
		"final_masteries": sim
	}


## Transactionally commits [param picks] (`[{cluster_id, mastery_id}]` or `{cluster_id: mastery_id}`)
## charging `reallocate_cost_lt_by_realm` per overwritten cluster through `MoneyLedger.player_pay(..., "burn_respec")`.
static func apply_masteries(
	c: Character, gd: GameData, tree: DaoDoTree, picks: Variant, db: WorldDB = null
) -> Dictionary:
	var v: Dictionary = validate_allocations(c, gd, tree, picks)
	if not bool(v.get("ok", false)):
		return v
	var fee_lt: int = int(v.get("reallocate_fee_lt", 0))
	var realloc_n: int = int(v.get("reallocated_count", 0))
	if fee_lt > 0:
		if c.linh_thach < fee_lt:
			return _val_err(
				"Reallocating %d Cluster Mastery option(s) costs %d linh thạch; you have %d." % [realloc_n, fee_lt, c.linh_thach],
				"insufficient_linh_thach",
				{"reallocate_fee_lt": fee_lt, "reallocated_count": realloc_n}
			)
		if db != null:
			MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
		else:
			c.linh_thach -= fee_lt
	var final_map: Dictionary = Character.normalize_dao_do_masteries(v["final_masteries"])
	c.dao_do_masteries = final_map
	var spent: int = int(v.get("spent", 0))
	var steps: Array = Array(v.get("steps", []))
	var lines: Array = []
	for st_v in steps:
		var sd: Dictionary = st_v as Dictionary
		if bool(sd.get("reallocated", false)):
			lines.append("Đạo Đồ Mastery #%d reallocated: %s." % [int(sd["cluster_id"]), str(sd["name"])])
		else:
			lines.append("Đạo Đồ Mastery #%d: %s (-1 Mastery pt)." % [int(sd["cluster_id"]), str(sd["name"])])
	if fee_lt > 0:
		lines.append("Mastery reallocation fee: -%d linh thạch." % fee_lt)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"spent": spent,
		"reallocated_count": realloc_n,
		"reallocate_fee_lt": fee_lt,
		"mastery_points_left": points_unspent(c, gd),
		"applied": steps,
		"lines": lines
	}


## Alias for [method apply_masteries] mirroring `SideTree.apply_allocations` & `DaoWay.apply_allocations`.
static func apply_allocations(
	c: Character, gd: GameData, tree: DaoDoTree, picks: Variant, db: WorldDB = null
) -> Dictionary:
	return apply_masteries(c, gd, tree, picks, db)


static func _resolve_unallocate_target(
	c: Character, target_id: Variant, gd: GameData = null, tree: DaoDoTree = null
) -> Dictionary:
	if c == null or c.dao_do_masteries.is_empty():
		return {}
	var cid_direct: int = _parse_cluster_id(target_id)
	if cid_direct >= 0:
		var ck_d: String = str(cid_direct)
		if c.dao_do_masteries.has(ck_d):
			var mid_d: String = str(c.dao_do_masteries[ck_d]).strip_edges()
			var gid_d: String = (
				option_group(gd, mid_d)
				if gd != null
				else (cluster_group(tree, cid_direct) if tree != null else "")
			)
			return {"cluster_id": cid_direct, "cluster_key": ck_d, "mastery_id": mid_d, "group_id": gid_d}
		return {}
	if not (target_id is String):
		return {}
	var target_s: String = (target_id as String).strip_edges()
	if target_s == "":
		return {}
	var sorted_keys: Array = c.dao_do_masteries.keys()
	sorted_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	# Match exact mastery_id first.
	for raw_k in sorted_keys:
		var ks: String = str(raw_k)
		var mid_v: String = str(c.dao_do_masteries[raw_k]).strip_edges()
		if mid_v == target_s:
			var cid_m: int = _parse_cluster_id(ks)
			var gid_m: String = (
				option_group(gd, mid_v)
				if gd != null
				else (cluster_group(tree, cid_m) if tree != null and cid_m >= 0 else "")
			)
			return {"cluster_id": cid_m, "cluster_key": ks, "mastery_id": mid_v, "group_id": gid_m}
	# Otherwise match by Mastery group_id (e.g., "fire_offense"), picking the first allocated cluster deterministically.
	for raw_k in sorted_keys:
		var ks: String = str(raw_k)
		var cid_g: int = _parse_cluster_id(ks)
		var mid_g: String = str(c.dao_do_masteries[raw_k]).strip_edges()
		var gid_g: String = (
			option_group(gd, mid_g)
			if gd != null
			else (cluster_group(tree, cid_g) if tree != null and cid_g >= 0 else "")
		)
		if gid_g == target_s:
			return {"cluster_id": cid_g, "cluster_key": ks, "mastery_id": mid_g, "group_id": gid_g}
	return {}


## Validates whether an allocated Cluster Mastery matching [param target_id] (a `cluster_id` int/string,
## `mastery_id`, or `group_id`) can be unallocated from [param c] (`Council P1-3`).
static func can_unallocate_mastery(
	c: Character, target_id: Variant, gd: GameData = null, tree: DaoDoTree = null
) -> Dictionary:
	if c == null:
		return {"ok": false, "reason": "No character available.", "reason_code": "missing_context", "cost_lt": 0}
	if gd != null and not data(gd).is_empty() and not allow_reallocate(gd):
		return {
			"ok": false,
			"reason": "Cluster Mastery reallocation is disabled.",
			"reason_code": "reallocate_disabled",
			"cost_lt": 0
		}
	var hit: Dictionary = _resolve_unallocate_target(c, target_id, gd, tree)
	if hit.is_empty():
		return {
			"ok": false,
			"reason": "No allocated Cluster Mastery found for '%s'." % str(target_id),
			"reason_code": "not_allocated",
			"cost_lt": 0
		}
	var fee_lt: int = reallocate_cost_lt(c, gd) if gd != null else 0
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"cluster_id": int(hit["cluster_id"]),
		"cluster_key": str(hit["cluster_key"]),
		"group_id": str(hit["group_id"]),
		"mastery_id": str(hit["mastery_id"]),
		"cost_lt": fee_lt,
	}


## Unallocates one Cluster Mastery matching [param target_id] (`cluster_id`, `mastery_id`, or `group_id`)
## on [param c] (`Council P1-3`), returning +1 Mastery Point and unblocking branch respec (`would_orphan_mastery`).
## Charges either one unreserved *Tẩy Mạch Đan* (`use_pill = true`; fails closed with `no_respec_pill`)
## or `reallocate_cost_lt(c, gd)` through `MoneyLedger.player_pay(..., "burn_respec")`.
static func unallocate_mastery(
	c: Character,
	target_id: Variant,
	gd: GameData = null,
	db: WorldDB = null,
	use_pill: bool = false,
	tree: DaoDoTree = null
) -> Dictionary:
	var chk: Dictionary = can_unallocate_mastery(c, target_id, gd, tree)
	if not bool(chk.get("ok", false)):
		return chk
	var fee_lt: int = int(chk.get("cost_lt", 0))
	var paid_with_pill: bool = false
	if use_pill:
		if not DaoDoTree._consume_respec_pill(c, db):
			return {
				"ok": false,
				"reason": "No unreserved Tẩy Mạch Đan available for respec.",
				"reason_code": "no_respec_pill",
				"cost_lt": fee_lt
			}
		paid_with_pill = true
		fee_lt = 0
	elif fee_lt > 0:
		if c.linh_thach < fee_lt:
			return {
				"ok": false,
				"reason": "Unallocating this Cluster Mastery costs %d linh thạch; you have %d." % [fee_lt, c.linh_thach],
				"reason_code": "insufficient_linh_thach",
				"cost_lt": fee_lt
			}
		if db != null:
			MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
		else:
			c.linh_thach -= fee_lt
	var ckey: String = str(chk["cluster_key"])
	var cid: int = int(chk["cluster_id"])
	var gid: String = str(chk["group_id"])
	var mid: String = str(chk["mastery_id"])
	var opt_name: String = str(option(gd, mid).get("name", mid)) if gd != null else mid
	c.dao_do_masteries.erase(ckey)
	var line: String = (
		"Đạo Đồ Mastery #%d unallocated: %s (+1 Mastery pt, used Tẩy Mạch Đan)." % [cid, opt_name]
		if paid_with_pill
		else (
			"Đạo Đồ Mastery #%d unallocated: %s (+1 Mastery pt, -%d linh thạch)." % [cid, opt_name, fee_lt]
			if fee_lt > 0
			else "Đạo Đồ Mastery #%d unallocated: %s (+1 Mastery pt)." % [cid, opt_name]
		)
	)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"cluster_id": cid,
		"group_id": gid,
		"mastery_id": mid,
		"cost_lt": fee_lt,
		"paid_with_pill": paid_with_pill,
		"mastery_points_left": points_unspent(c, gd) if gd != null else 0,
		"lines": [line],
	}


static func _parse_cluster_id(raw: Variant) -> int:
	if raw is int:
		return int(raw) if int(raw) >= 0 else -1
	if raw is float and DataRegistry.is_json_int(raw):
		var iv: int = int(raw)
		return iv if iv >= 0 else -1
	if raw is String:
		var s: String = (raw as String).strip_edges()
		if s.is_valid_int():
			var iv2: int = s.to_int()
			return iv2 if iv2 >= 0 else -1
	return -1


## Canonical StatSheet breakdown source label for a Cluster Mastery option.
static func source_name(option_name: String) -> String:
	return "Đạo Đồ Mastery: %s" % option_name


## Returns deduplicated combat/rule Effect names held across [param c]'s allocated Cluster Masteries,
static func held_effects(c: Character, gd: GameData) -> Array:
	if c == null or gd == null or c.dao_do_masteries.is_empty():
		return []
	var cat: Dictionary = _catalog_for(gd)
	var by_id: Dictionary = cat["options_by_id"] as Dictionary
	if by_id.is_empty():
		return []
	var seen: Dictionary = {}
	for k in c.dao_do_masteries:
		var mid: String = str(c.dao_do_masteries[k])
		var opt_v: Variant = by_id.get(mid, null)
		if opt_v is Dictionary:
			var eff: String = str((opt_v as Dictionary).get("effect", "")).strip_edges()
			if eff != "":
				seen[eff] = true
	if seen.is_empty():
		return []
	var out: Array = seen.keys()
	if out.size() > 1:
		out.sort()
	return out


static func _emit_mod_row(
	mode: int, sheet: StatSheet, out: Array, src: String, st: String, val: float, sc_v: Variant, has_sc: bool
) -> void:
	if mode == 0:
		out.append(
			{
				"source": src,
				"stat": st,
				"value": val,
				"scope": (sc_v as Array).duplicate() if has_sc else [],
				"kind": StatSheet.KIND_TREE
			}
		)
	elif mode == 1:
		if has_sc:
			sheet.add_mod(src, st, val, StatSheet.KIND_TREE, sc_v as Array)
		else:
			sheet.add_mod(src, st, val, StatSheet.KIND_TREE)
	elif has_sc:
		sheet.add_scoped_combat_mod(st, val, sc_v as Array)
	else:
		sheet.add_mod_num(st, val)


static func _emit_mods(c: Character, gd: GameData, tree: DaoDoTree, mode: int, sheet: StatSheet, out: Array) -> void:
	if c == null or gd == null or tree == null or c.dao_do_masteries.is_empty():
		return
	if mode != 0 and sheet == null:
		return
	var by_id: Dictionary = _catalog_for(gd)["options_by_id"] as Dictionary
	if by_id.is_empty():
		return
	var need_src: bool = mode <= 1
	var allow_scoped: bool = mode != 2
	var ckeys: Array = c.dao_do_masteries.keys()
	if need_src and ckeys.size() > 1:
		ckeys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	var amp_by_cluster: Dictionary = {}
	for raw_ck in ckeys:
		var cid: int = _parse_cluster_id(raw_ck)
		if cid < 0:
			continue
		var mid: String = str(c.dao_do_masteries[raw_ck])
		var opt_v: Variant = by_id.get(mid, null)
		if not (opt_v is Dictionary):
			continue
		var opt: Dictionary = opt_v as Dictionary
		var src: String = source_name(str(opt.get("name", mid))) if need_src else ""
		var mods_v: Variant = opt.get("mods", null)
		if mods_v is Array:
			for raw_m in mods_v as Array:
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var sc_v: Variant = m.get("scope", null)
				var has_sc: bool = sc_v is Array and not (sc_v as Array).is_empty()
				if has_sc and not allow_scoped:
					continue
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				if st == "" or val == 0.0:
					continue
				_emit_mod_row(mode, sheet, out, src, st, val, sc_v, has_sc)
		var amp_pct: float = float(opt.get("cluster_amp_pct", 0.0))
		if amp_pct != 0.0:
			amp_by_cluster[cid] = [amp_pct / 100.0, src]
	if amp_by_cluster.is_empty() or c.tree_nodes.is_empty():
		return
	var scales: Dictionary = {}
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var gate_checked: bool = false
	var gate: bool = false
	var nodes_map: Dictionary = tree.nodes
	for a in c.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(a), null)
		if not (nd_v is Dictionary):
			continue
		var nd: Dictionary = nd_v as Dictionary
		if not nd.has("cluster") or nd["cluster"] == null:
			continue
		var amp_entry_v: Variant = amp_by_cluster.get(int(nd["cluster"]), null)
		if amp_entry_v == null:
			continue
		var mods_v2: Variant = nd.get("mods", null)
		if not (mods_v2 is Array) or (mods_v2 as Array).is_empty():
			continue
		var ak: String = str(nd.get("area", "exact"))
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			if int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_CHAOS and not gate_checked:
				gate = tree.gate_open(lc, gd)
				gate_checked = true
			scale = tree.node_scale_for(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		var amp_entry: Array = amp_entry_v as Array
		var amp_factor: float = float(amp_entry[0])
		var amp_src: String = str(amp_entry[1])
		for raw_m2 in mods_v2 as Array:
			var m2: Dictionary = raw_m2 as Dictionary
			var sc_v2: Variant = m2.get("scope", null)
			var has_sc2: bool = sc_v2 is Array and not (sc_v2 as Array).is_empty()
			if has_sc2 and not allow_scoped:
				continue
			var st2: String = str(m2.get("stat", ""))
			var val2: float = float(m2.get("value", 0.0)) * scale * amp_factor
			if st2 == "" or val2 == 0.0:
				continue
			_emit_mod_row(mode, sheet, out, amp_src, st2, val2, sc_v2, has_sc2)


## Collects all active Cluster Mastery modifier lines (including `cluster_amp_pct` amplified cluster
static func collect_mods(c: Character, gd: GameData, tree: DaoDoTree) -> Array:
	var out: Array = []
	_emit_mods(c, gd, tree, 0, null, out)
	return out


## Injects all Cluster Mastery modifiers (direct option mods + `cluster_amp_pct` cluster marks)
static func add_mods_to_sheet(c: Character, gd: GameData, tree: DaoDoTree, sheet: StatSheet) -> void:
	_emit_mods(c, gd, tree, 1, sheet, [])


## Fast numeric-only Cluster Mastery modifier injection for [method StatSheet.build_numeric]
static func add_mods_numeric(c: Character, gd: GameData, tree: DaoDoTree, sheet: StatSheet) -> void:
	_emit_mods(c, gd, tree, 2, sheet, [])


## Fast combat-mode Cluster Mastery modifier injection for [method StatSheet.build_combat] /
static func add_mods_combat(c: Character, gd: GameData, tree: DaoDoTree, sheet: StatSheet) -> void:
	_emit_mods(c, gd, tree, 3, sheet, [])
