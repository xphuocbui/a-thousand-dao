class_name NativeDaoDoAllocator
extends RefCounted
## Thin ADR-0015-safe GDScript adapter for the native C++17 [code]DaoDoAllocator[/code] GDExtension.
##
## Discovers [code]DaoDoAllocator[/code] exclusively through [method ClassDB.class_exists] /
## [method ClassDB.instantiate] / [method Object.call] so a missing DLL or export without the
## GDExtension parses cleanly and falls back transparently to GDScript.
##
## Caches packed [code]NativeDaoDoGraph[/code] handles by [method Object.get_instance_id] (validated via
## [method @GlobalScope.is_same] + structural counts, zero [WeakRef] allocations) and packed
## [code]NativeDaoDoConfig[/code] handles by [method Object.get_instance_id] (validated via
## [method @GlobalScope.is_same] on all six underlying [GameData] dictionaries).

const _MAX_CACHE_ENTRIES: int = 64
const _SMALL_TREE_EDGE_CHECK_LIMIT: int = 64

const _KIND_TO_BYTE := {
	"start": 0,
	"road": 1,
	"small": 2,
	"notable": 3,
	"keystone": 4,
}

static var _mutex: Mutex = Mutex.new()
static var _core: RefCounted = null
static var _graph_cache: Dictionary = {}
static var _config_cache: Dictionary = {}


## Returns true when the native [code]DaoDoAllocator[/code] GDExtension class is registered in [ClassDB].
static func is_available() -> bool:
	return ClassDB.class_exists(&"DaoDoAllocator")


## Lazily instantiates and returns the shared [code]DaoDoAllocator[/code] handle, or [code]null[/code] if unavailable.
static func get_allocator() -> RefCounted:
	_mutex.lock()
	if _core != null:
		var cached: RefCounted = _core
		_mutex.unlock()
		return cached
	if not ClassDB.class_exists(&"DaoDoAllocator"):
		_mutex.unlock()
		return null
	var inst: Object = ClassDB.instantiate(&"DaoDoAllocator")
	if inst is RefCounted:
		_core = inst as RefCounted
	var out: RefCounted = _core
	_mutex.unlock()
	return out


## Clears cached packed graphs, packed configs, and the shared allocator handle (for test isolation / leak checks).
static func clear_caches() -> void:
	_mutex.lock()
	_graph_cache.clear()
	_config_cache.clear()
	_core = null
	_mutex.unlock()


## Returns the cached packed native graph for [param tree], packing it once on first use.
static func pack_graph_cached(tree: DaoDoTree) -> RefCounted:
	if tree == null:
		return null
	var core: RefCounted = get_allocator()
	if core == null:
		return null

	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var n_starts: int = tree.starts.size()
	var base: String = tree.baseline
	var small_edges: int = _count_edges(tree) if n_nodes <= _SMALL_TREE_EDGE_CHECK_LIMIT else -1

	_mutex.lock()
	var existing: Variant = _graph_cache.get(tid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if is_instance_id_valid(tid) and is_same(instance_from_id(tid), tree) \
				and int(ed.get("node_count", -1)) == n_nodes \
				and int(ed.get("start_count", -1)) == n_starts \
				and str(ed.get("baseline", "")) == base \
				and (small_edges < 0 or int(ed.get("edge_count", -1)) == small_edges):
			var hit: RefCounted = ed.get("handle") as RefCounted
			_mutex.unlock()
			return hit
	_mutex.unlock()

	var desc: Dictionary = _build_graph_desc(tree)
	var edge_count: int = (desc["adj_raw_dsts"] as PackedInt32Array).size()
	var handle_v: Variant = core.call(&"pack_graph", desc)
	if not (handle_v is RefCounted):
		return null
	var handle: RefCounted = handle_v as RefCounted
	var err: String = str(handle.call(&"get_error"))
	if err != "":
		push_error("NativeDaoDoAllocator: pack_graph failed: %s" % err)
		return null

	_mutex.lock()
	if _graph_cache.size() >= _MAX_CACHE_ENTRIES:
		_prune_dead_ids(_graph_cache)
	_graph_cache[tid] = {
		"handle": handle,
		"node_count": n_nodes,
		"start_count": n_starts,
		"baseline": base,
		"edge_count": edge_count,
	}
	_mutex.unlock()
	return handle


## Returns the cached packed native config for [param gd], repacking automatically if any underlying file dictionary changed.
static func pack_config_cached(gd: GameData) -> RefCounted:
	if gd == null:
		return null
	var core: RefCounted = get_allocator()
	if core == null:
		return null

	var gid: int = gd.get_instance_id()
	var wg: Dictionary = gd.file("world_generation")
	var dt: Dictionary = gd.file("dao_do_tree")
	var ce: Dictionary = gd.file("character_elements")
	var ca: Dictionary = gd.file("character_attributes")
	var dc: Dictionary = gd.file("dao_do_capabilities")
	var fx: Dictionary = gd.file("combat_effects")

	_mutex.lock()
	var existing: Variant = _config_cache.get(gid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) \
				and is_same(ed.get("wg", null), wg) \
				and is_same(ed.get("dt", null), dt) \
				and is_same(ed.get("ce", null), ce) \
				and is_same(ed.get("ca", null), ca) \
				and is_same(ed.get("dc", null), dc) \
				and is_same(ed.get("fx", null), fx):
			var hit: RefCounted = ed.get("handle") as RefCounted
			_mutex.unlock()
			return hit
	_mutex.unlock()

	var desc: Dictionary = _build_config_desc(wg, dt, ce, ca, dc, fx)
	var handle_v: Variant = core.call(&"pack_config", desc)
	if not (handle_v is RefCounted):
		return null
	var handle: RefCounted = handle_v as RefCounted
	var err: String = str(handle.call(&"get_error"))
	if err != "":
		push_error("NativeDaoDoAllocator: pack_config failed: %s" % err)
		return null

	_mutex.lock()
	if _config_cache.size() >= _MAX_CACHE_ENTRIES:
		_prune_dead_ids(_config_cache)
	_config_cache[gid] = {
		"handle": handle,
		"wg": wg,
		"dt": dt,
		"ce": ce,
		"ca": ca,
		"dc": dc,
		"fx": fx,
	}
	_mutex.unlock()
	return handle


## Executes the native Đạo Đồ greedy frontier allocator for [param c] and applies all mutations in place.
## Returns [code]true[/code] on success; returns [code]false[/code] without mutating [param c] or [param rng] if
## the native allocator is unavailable or refuses the inputs (allowing the caller to fall back to GDScript).
static func allocate(gd: GameData, tree: DaoDoTree, c: Character, rng: RandomNumberGenerator, focus: Array,
		stats: Dictionary = {}, budget_ms_override: float = NAN) -> bool:
	if gd == null or tree == null or c == null or rng == null:
		return false
	var core: RefCounted = get_allocator()
	if core == null:
		return false
	var ngraph: RefCounted = pack_graph_cached(tree)
	if ngraph == null:
		return false
	var ncfg: RefCounted = pack_config_cached(gd)
	if ncfg == null:
		return false

	var initial_open := PackedInt32Array()
	var n_open: int = c.tree_nodes.size()
	initial_open.resize(n_open)
	for i in n_open:
		initial_open[i] = int(c.tree_nodes[i])

	var initial_caps := PackedInt32Array()
	var n_caps: int = c.capabilities.size()
	initial_caps.resize(n_caps)
	for i in n_caps:
		initial_caps[i] = int(c.capabilities[i])

	var focus_arr := PackedStringArray()
	for f in focus:
		if f is String or f is StringName:
			focus_arr.append(String(f))

	var res_v: Variant = core.call(&"allocate", ngraph, ncfg, initial_open, c.tree_points, c.realm_index,
			initial_caps, c.linh_can.elements, c.linh_can.variants, c.linh_can.road, focus_arr, rng,
			budget_ms_override)
	if not (res_v is Dictionary):
		return false
	var res: Dictionary = res_v as Dictionary
	if not res.has("opened"):
		return false

	var opened: PackedInt32Array = res["opened"]
	for nid in opened:
		c.tree_nodes.append(nid)
	c.tree_points -= opened.size()

	var road_final: Dictionary = res["road_final"]
	if not road_final.is_empty():
		var lc_road: Dictionary = c.linh_can.road
		for k in road_final:
			lc_road[k] = float(road_final[k])
		c.linh_can.recompute_derived(gd)

	var new_caps: PackedInt32Array = res["new_caps"]
	for cap_id in new_caps:
		c.grant_capability(cap_id)

	stats["pushes"] = int(res["pushes"])
	stats["pops"] = int(res["pops"])
	stats["scans"] = 0
	stats["budget_exceeded"] = bool(res["budget_exceeded"])
	return true


## Executes the native Đạo Đồ greedy frontier allocator directly on a WorldDB person record [param rec]
## in place with zero [Character] or [LinhCan] object allocations. Reads `tree_nodes`, `tree_points`,
## `realm_index`, `capabilities`, and `linh_can` from [param rec] and writes allocated `tree_nodes`,
## `tree_points`, `capabilities`, and `linh_can` (`road` + recomputed derived `variants`) back in place.
## Returns [code]true[/code] on success; returns [code]false[/code] without mutating [param rec] or
## [param rng] if the native allocator is unavailable or refuses the inputs.
static func allocate_record(rec: Dictionary, gd: GameData, rng: RandomNumberGenerator, focus: Array,
		stats: Dictionary = {}, tree_override: DaoDoTree = null, budget_ms_override: float = NAN) -> bool:
	if rec.is_empty() or gd == null or rng == null:
		return false
	var tree: DaoDoTree = tree_override if tree_override != null else DaoDoTree.load_map(gd)
	if tree == null:
		return false
	var core: RefCounted = get_allocator()
	if core == null:
		return false
	var ngraph: RefCounted = pack_graph_cached(tree)
	if ngraph == null:
		return false
	var ncfg: RefCounted = pack_config_cached(gd)
	if ncfg == null:
		return false
	var focus_arr := PackedStringArray()
	for f in focus:
		if f is String or f is StringName:
			focus_arr.append(String(f))
	return allocate_record_packed(core, ngraph, ncfg, rec, gd, rng, focus_arr, stats, budget_ms_override)


## Fast pre-packed entry point for [BuildGenerator.on_stage_up] when `core`, `ngraph`, `ncfg`, and `focus_arr`
## are already cached on the generator (zero per-call Mutex locks or GameData file lookups).
static func allocate_record_packed(core: RefCounted, ngraph: RefCounted, ncfg: RefCounted, rec: Dictionary,
		gd: GameData, rng: RandomNumberGenerator, focus_arr: PackedStringArray,
		stats: Dictionary = {}, budget_ms_override: float = NAN) -> bool:
	if core == null or ngraph == null or ncfg == null or rec.is_empty() or gd == null or rng == null:
		return false

	var tn_v: Variant = rec.get("tree_nodes", null)
	var tn_arr: Array = tn_v as Array if tn_v is Array else []
	var initial_open: PackedInt32Array = PackedInt32Array(tn_arr) if not tn_arr.is_empty() else PackedInt32Array()

	var cap_v: Variant = rec.get("capabilities", null)
	var cap_arr: Array = cap_v as Array if cap_v is Array else []
	var initial_caps: PackedInt32Array = PackedInt32Array(cap_arr) if not cap_arr.is_empty() else PackedInt32Array()

	var lc_v: Variant = rec.get("linh_can", null)
	var lc: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
	var els_v: Variant = lc.get("elements", null)
	var lc_elements: Dictionary = els_v as Dictionary if els_v is Dictionary else {}
	var vars_v: Variant = lc.get("variants", null)
	var lc_variants: Dictionary = vars_v as Dictionary if vars_v is Dictionary else {}
	var road_v: Variant = lc.get("road", null)
	var lc_road: Dictionary = road_v as Dictionary if road_v is Dictionary else {}

	var tree_points: int = int(rec.get("tree_points", 0))
	var realm_index: int = int(rec.get("realm_index", 0))
	var res_v: Variant = core.call(&"allocate", ngraph, ncfg, initial_open, tree_points, realm_index,
			initial_caps, lc_elements, lc_variants, lc_road, focus_arr, rng, budget_ms_override)
	if not (res_v is Dictionary):
		return false
	var res: Dictionary = res_v as Dictionary
	if not res.has("opened"):
		return false

	var opened: PackedInt32Array = res["opened"]
	if not (tn_v is Array):
		tn_arr = []
		rec["tree_nodes"] = tn_arr
	for nid in opened:
		tn_arr.append(nid)
	rec["tree_points"] = tree_points - opened.size()

	var road_final: Dictionary = res["road_final"]
	if not road_final.is_empty():
		if not (lc_v is Dictionary):
			lc = {"elements": {}, "variants": {}, "road": {}, "rolled": [], "declined": []}
			rec["linh_can"] = lc
			lc_elements = lc["elements"] as Dictionary
			lc_variants = lc["variants"] as Dictionary
			lc_road = lc["road"] as Dictionary
		elif not (road_v is Dictionary):
			lc_road = {}
			lc["road"] = lc_road
		for k in road_final:
			lc_road[k] = float(road_final[k])
		if not lc_variants.is_empty():
			_recompute_lc_derived_dict(lc_elements, lc_variants, lc_road, gd)

	var new_caps: PackedInt32Array = res["new_caps"]
	if not new_caps.is_empty():
		if not (cap_v is Array):
			cap_arr = []
			rec["capabilities"] = cap_arr
		for cap_id in new_caps:
			if not cap_arr.has(cap_id):
				cap_arr.append(cap_id)

	stats["pushes"] = int(res["pushes"])
	stats["pops"] = int(res["pops"])
	stats["scans"] = 0
	stats["budget_exceeded"] = bool(res["budget_exceeded"])
	return true


static func _lc_purity_dict(elements: Dictionary, variants: Dictionary, road: Dictionary, id: String) -> float:
	var r: float = float(road.get(id, 0.0))
	if elements.has(id):
		return float(elements[id]) + r
	return float(variants.get(id, 0.0)) + r


static func _lc_parent_purity_dict(elements: Dictionary, variants: Dictionary, road: Dictionary,
		variant_parents: Dictionary, variant_id: String) -> float:
	var parents: Array = variant_parents.get(variant_id, [])
	if parents.is_empty():
		return 0.0
	if parents.size() == 1:
		return _lc_purity_dict(elements, variants, road, str(parents[0]))
	var product: float = 1.0
	for e in parents:
		product *= _lc_purity_dict(elements, variants, road, str(e))
	return roundf(pow(product, 1.0 / float(parents.size())))


static func _recompute_lc_derived_dict(elements: Dictionary, variants: Dictionary, road: Dictionary, gd: GameData) -> void:
	var lc_cfg: Dictionary = gd.attributes().linh_can
	var variant_parents: Dictionary = lc_cfg.get("variant_parents", {})
	var purity_factor: float = float(lc_cfg.variant_purity_factor)
	for id in variants.keys():
		var id_s: String = str(id)
		var vdef: Dictionary = gd.variant(id_s)
		if str(vdef.get("origin", "")) != "innate":
			if variant_parents.has(id_s):
				variants[id] = maxf(_lc_parent_purity_dict(elements, variants, road, variant_parents, id_s), 1.0)
			else:
				var req: Array = vdef.get("requires", [])
				if req.is_empty():
					variants[id] = 0.0
				else:
					var product: float = 1.0
					for e in req:
						product *= _lc_purity_dict(elements, variants, road, str(e))
					var mean: float = pow(product, 1.0 / float(req.size()))
					variants[id] = maxf(roundf(purity_factor * mean), 1.0)
		else:
			variants[id] = maxf(float(variants[id]), _lc_parent_purity_dict(elements, variants, road, variant_parents, id_s))


static func _count_edges(tree: DaoDoTree) -> int:
	var total: int = 0
	for nid in tree.nodes:
		var links: Variant = (tree.nodes[nid] as Dictionary).get("links")
		if links is Array:
			total += (links as Array).size()
	return total


static func _prune_dead_ids(cache: Dictionary) -> void:
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= _MAX_CACHE_ENTRIES:
		cache.clear()


static func _build_graph_desc(tree: DaoDoTree) -> Dictionary:
	var n: int = tree.nodes.size()
	var node_ids := PackedInt32Array()
	node_ids.resize(n)
	var kind_idx := PackedByteArray()
	kind_idx.resize(n)
	var custom_kinds := {}
	var area_kinds := PackedByteArray()
	area_kinds.resize(n)
	var area_id_offsets := PackedInt32Array()
	area_id_offsets.resize(n + 1)
	var area_id_strs := PackedStringArray()
	var gated := PackedByteArray()
	gated.resize(n)
	var caps := PackedInt32Array()
	caps.resize(n)
	var effect_nodes := PackedInt32Array()
	var effect_strs := PackedStringArray()
	var adj_offsets := PackedInt32Array()
	adj_offsets.resize(n + 1)
	var adj_raw_dsts := PackedInt32Array()
	var grant_offsets := PackedInt32Array()
	grant_offsets.resize(n + 1)
	var grant_keys := PackedStringArray()
	var grant_weights := PackedFloat64Array()

	var idx: int = 0
	for raw_id_v in tree.nodes:
		var nd: Dictionary = tree.nodes[raw_id_v]
		node_ids[idx] = int(raw_id_v)
		var kstr: String = str(nd.get("kind", ""))
		var kb: Variant = _KIND_TO_BYTE.get(kstr)
		if kb != null:
			kind_idx[idx] = int(kb)
		else:
			kind_idx[idx] = 255
			custom_kinds[idx] = kstr
		area_kinds[idx] = int(nd.get("area_kind", DaoDoTree.AREA_EXACT))
		area_id_offsets[idx] = area_id_strs.size()
		var aids: Variant = nd.get("area_ids")
		if aids is Array:
			for aid in aids as Array:
				area_id_strs.append(str(aid))
		gated[idx] = 1 if bool(nd.get("gated", false)) else 0
		caps[idx] = int(nd.get("cap", 0)) if nd.has("cap") else 0
		if nd.has("effect"):
			var ef: String = str(nd["effect"])
			if ef != "":
				effect_nodes.append(idx)
				effect_strs.append(ef)
		adj_offsets[idx] = adj_raw_dsts.size()
		var links: Variant = nd.get("links")
		if links is Array:
			for nb in links as Array:
				adj_raw_dsts.append(int(nb))
		grant_offsets[idx] = grant_keys.size()
		if nd.has("grants"):
			var gr: Variant = nd["grants"]
			if gr is Dictionary:
				var grd: Dictionary = gr as Dictionary
				for gk in grd:
					grant_keys.append(str(gk))
					grant_weights.append(float(grd[gk]))
		idx += 1

	area_id_offsets[n] = area_id_strs.size()
	adj_offsets[n] = adj_raw_dsts.size()
	grant_offsets[n] = grant_keys.size()

	return {
		"node_ids": node_ids,
		"kind_idx": kind_idx,
		"custom_kinds": custom_kinds,
		"area_kinds": area_kinds,
		"area_id_offsets": area_id_offsets,
		"area_id_strs": area_id_strs,
		"gated": gated,
		"caps": caps,
		"effect_nodes": effect_nodes,
		"effect_strs": effect_strs,
		"adj_offsets": adj_offsets,
		"adj_raw_dsts": adj_raw_dsts,
		"grant_offsets": grant_offsets,
		"grant_keys": grant_keys,
		"grant_weights": grant_weights,
	}


static func _build_config_desc(wg: Dictionary, dt: Dictionary, ce: Dictionary, ca: Dictionary, dc: Dictionary,
		fx: Dictionary) -> Dictionary:
	var nb_v: Variant = wg.get("npc_builds")
	var nb: Dictionary = nb_v as Dictionary if nb_v is Dictionary else {}
	var ks_v: Variant = nb.get("tree_kind_scores")
	var kind_scores: Dictionary = ks_v as Dictionary if ks_v is Dictionary else {}

	var el_fx_v: Variant = ce.get("element_effects")
	var el_fx: Dictionary = el_fx_v as Dictionary if el_fx_v is Dictionary else {}

	var lc_v: Variant = ca.get("linh_can")
	var lc_cfg: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}

	var cycle := PackedStringArray()
	var cyc_v: Variant = ce.get("cycle")
	if cyc_v is Array:
		for e in cyc_v as Array:
			cycle.append(str(e))

	var variants: Array = []
	var vars_v: Variant = ce.get("variants")
	if vars_v is Array:
		for v in vars_v as Array:
			if not (v is Dictionary):
				continue
			var vd: Dictionary = v as Dictionary
			var req := PackedStringArray()
			var req_v: Variant = vd.get("requires")
			if req_v is Array:
				for r in req_v as Array:
					req.append(str(r))
			variants.append({
				"id": str(vd.get("id", "")),
				"is_innate": str(vd.get("origin", "")) == "innate",
				"requires": req,
			})

	var vp_v: Variant = lc_cfg.get("variant_parents")
	var variant_parents: Dictionary = vp_v as Dictionary if vp_v is Dictionary else {}

	var caps_v: Variant = dc.get("capabilities")
	var caps: Array = caps_v as Array if caps_v is Array else []

	var effs_v: Variant = fx.get("effects")
	var effs: Dictionary = effs_v as Dictionary if effs_v is Dictionary else {}

	return {
		"kind_scores": kind_scores,
		"focus_weight": float(nb.get("tree_focus_weight", 2.0)),
		"score_jitter": float(nb.get("tree_score_jitter", 0.5)),
		"alloc_budget_ms": float(nb.get("tree_alloc_budget_ms", 50.0)),
		"alloc_max_pops": maxi(0, int(nb.get("tree_alloc_max_pops", 2000))),
		"cap_realm_min": int(dt.get("cap_realm_min", 2)),
		"road_purity": float(dt.get("road_purity", 0.5)),
		"chaos_gate_purity": float(dt.get("chaos_gate_purity", 30.0)),
		"tree_scale_base": float(el_fx.get("tree_scale_base", 0.5)),
		"absent_element_tree_scale": float(el_fx.get("absent_element_tree_scale", 0.25)),
		"variant_purity_factor": float(lc_cfg.get("variant_purity_factor", 0.8)),
		"element_cycle": cycle,
		"variants": variants,
		"variant_parents": variant_parents,
		"capabilities": caps,
		"combat_effects": effs,
	}
