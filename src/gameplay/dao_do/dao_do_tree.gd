class_name DaoDoTree
extends RefCounted
## Đạo Đồ: the passive tree, the hand-drawn v5 map with its content (ADR-0004), loaded from

## The data file the map is read from.
const MAP_FILE := "dao_do_map"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
## The id baseline a save's tree state belongs to (rule 19). Saves without it come from the generated map.
const BASELINE := "v5"
## Area kinds (rule 4).
const AREA_EXACT := 0
const AREA_ELEMENT := 1
const AREA_VARIANT := 2
const AREA_BORDER := 3
const AREA_CHAOS := 4
## The variant whose root opens the Chaos land at any purity (rule 3).
const CHAOS := "hon_don"
## Canonical base names of shipped Đạo Đồ Effects with out-of-fight or post-fight hosts (`m2-gd-006`).
const EFFECT_SPIRIT_GARDEN := "Spirit Garden"
const EFFECT_SUN_NEVER_SETS := "Sun That Never Sets"
const EFFECT_ALCHEMISTS_HEART := "Alchemist's Heart"
const EFFECT_EARTH_VEIN_TAP := "Earth Vein Tap"
const EFFECT_BURNING_LIFESPAN := "Burning Lifespan"
## Per-realm permanent `dao_tam` gain cap for Sun That Never Sets (`#8995`, reset on great breakthrough).
const SUN_DAO_TAM_PER_REALM_CAP := 10
## Capability #20 (Concealed Breath), suppressed while Sun That Never Sets is held.
const CAP_CONCEALED_BREATH := 20
## Default Linh Thạch cost per refunded Đạo Đồ leaf node by realm index (`R0..R4`; `MP-16`).
const RESPEC_COST_LT_BY_REALM := [20, 120, 800, 5000, 30000]
## Linear-to-concave knee node multiplier for subtree respec (`Council P1-3`, `Opus P2-4`).
## Below this knee, subtree respec scales 1:1 per node; past the knee, cost grows smoothly along a
## strictly increasing concave curve (no hard ceiling per `scale-without-caps.md`).
const RESPEC_SUBTREE_MAX_NODES_BILLED := 10
const RESPEC_SUBTREE_LOG_SCALE := 3.6
const RESPEC_SUBTREE_LOG_DIV := 4.0
const RESPEC_SUBTREE_LINEAR_TAIL := 0.05
const RESPEC_SUBTREE_PILL_KNEE := 12
const RESPEC_SUBTREE_PILL_LOG_DIV := 6.0
## Dedicated Meridian-Cleansing Pill template ID accepted for respec (`Opus GP-06`, `Q5A`).
## `tay_tuy_dan` (+6 root purity) is intentionally excluded so players never burn a purity pill on respec.
const RESPEC_PILL_ID := "tay_mach_dan"
const RESPEC_PILL_IDS := ["tay_mach_dan"]
## Domain stat-family classification table used by [method start_preview_9pt] when no caller override is supplied.
const DEFAULT_STAT_FAMILIES := {
	"offence": ["accuracy_pct", "art_cost_pct", "art_speed_pct", "attack_pct", "basic_speed_pct", "convert_pct",
		"crit_chance_pct", "crit_damage_pct", "curse_effect_pct", "pierce_pct", "resist_pen_pct",
		"stack_duration_pct", "stack_effect_pct", "status_duration_pct", "ward_bill_pct", "x_soul"],
	"defence": ["block_rating", "body_shield_pct", "defense_pct", "evade_pct", "khi_huyet_pct",
		"resist_pct", "soul_res_pct", "status_resist_pct", "timer_resist_pct", "ward_efficiency_pct"],
	"sustain": ["healing_pct", "healing_taken_pct", "health_regen_inc_pct", "health_regen_pct",
		"leech_linh_luc_pct", "linh_luc_on_crit_pct", "linh_luc_on_hit_pct", "linh_luc_pct",
		"linh_luc_regen_inc_pct", "linh_luc_regen_pct", "reserve_eff_pct"],
	"cultivation": ["breakthrough_chance", "can_cot", "cultivation_speed_pct", "dan_doc_decay",
		"dan_doc_resist_pct", "dao_tam", "density_bonus", "khi_van", "lifespan_pct", "mi_luc",
		"ngo_tinh", "qi_deviation_pct", "tam_ma_resist_pct", "than_hon"],
}

## Node id -> {id, x, y, kind, name, area, gate, cluster, grants, mods, pending, cap, effect, closes, links,
var nodes: Dictionary = {}
## Element or variant id -> start node id.
var starts: Dictionary = {}
## Start node id -> element or variant id.
var start_of: Dictionary = {}
## The map's baseline ("v5").
var baseline: String = ""

static var _cache: Dictionary = {}
static var _cache_mutex: Mutex = Mutex.new()
## Cached node IDs per GameData instance id -> {effect_base_name: Array[int]}.
static var _effect_nodes_by_name_cache: Dictionary = {}
## Node id -> its modifier lines before the land scale (collect_mods); nodes never change after loading.
var _lines_cache: Dictionary = {}
var _state_mutex: Mutex = Mutex.new()
var _path_mutex: Mutex = Mutex.new()
## Fast pre-parsed modifier packs for nodes with non-empty plain mods: nid -> [area_str, nd, stats: PackedStringArray, vals: PackedFloat64Array]
var _fast_plain_mods: Dictionary = {}
## Node id -> effect string for ONLY the handful of nodes that carry an Effect (keystones & crown notables).
var _effect_nodes: Dictionary = {}
## Dense CSR graph and per-node packed tables built once in [method _read] for zero-alloc O(visited) [method path_to].
var _node_count: int = 0
var _use_dense_id: bool = false
var _max_id: int = -1
var _id_to_idx := PackedInt32Array()
var _id_to_idx_dict: Dictionary = {}
var _idx_to_id := PackedInt32Array()
var _adj_off := PackedInt32Array()
var _adj_dst := PackedInt32Array()
var _node_flags := PackedByteArray()  # bit 0: gated, bit 1: has_cap
var _node_mod_w := PackedFloat64Array()
var _node_area_idx := PackedInt32Array()
var _area_defs: Array = []  # area_idx -> [area_kind: int, id0: String, id1: String]
var _grant_off := PackedInt32Array()
var _grant_val := PackedFloat64Array()
## Dense CSR plain-mod tables, effect masks, and compact area-scale metadata (built once in [method _build_csr]).
var _mod_off := PackedInt32Array()
var _mod_stat_idx := PackedInt32Array()
var _mod_val := PackedFloat64Array()
var _plain_stat_names := PackedStringArray()
var _node_has_effect := PackedByteArray()
var _id_has_effect := PackedByteArray()
var _area_kind := PackedInt32Array()
var _area_arg0 := PackedInt32Array()
var _area_arg1 := PackedInt32Array()
var _area_el_names := PackedStringArray()
var _area_var_names := PackedStringArray()
var _has_chaos_area: bool = false
## Lazy persistent native [code]NativeDaoDoTree[/code] handle (baked once per instance when available).
var _native_tree: RefCounted = null
var _native_bake_attempted: bool = false
## Per-GameData cached [code]units_by_stat_idx[/code] array for native [method add_mods_numeric].
var _units_arr_gd_id: int = 0
var _units_arr_frozen: bool = false
var _units_arr_reg: Variant = null
var _units_arr_labels: Variant = null
var _units_arr_dict: Dictionary = {}
var _units_arr_dict_size: int = -1
var _units_arr_all_cached: bool = false
var _units_arr := PackedFloat64Array()
## Reusable generation-stamped scratch buffers for bidirectional [method path_to] (main-thread only).
var _path_gen: int = 0
var _bfs_stamp := PackedInt32Array()
var _bfs_dist := PackedInt32Array()
var _bfs_queue := PackedInt32Array()
var _rev_stamp := PackedInt32Array()
var _rev_dist := PackedInt32Array()
var _rev_queue := PackedInt32Array()
var _meet_nodes := PackedInt32Array()
var _dag_stamp := PackedInt32Array()
var _dag_nodes := PackedInt32Array()
var _dp_val := PackedFloat64Array()
var _dp_parent := PackedInt32Array()


static func _sweep_wr(cache: Dictionary) -> void:
	var dead: Array = []
	for k in cache:
		if not (cache[k] is Array) or ((cache[k] as Array)[0] as WeakRef).get_ref() == null: dead.append(k)
	for k in dead: cache.erase(k)


## The map from game data. Built once per [GameData] and shared: the tree is read-only.
static func load_map(gd: GameData) -> DaoDoTree:
	var key: int = gd.get_instance_id()
	_cache_mutex.lock()
	var hit: Variant = _cache.get(key)
	if hit is Array and is_same(((hit as Array)[0] as WeakRef).get_ref(), gd):
		var cached: DaoDoTree = (hit as Array)[1] as DaoDoTree
		_cache_mutex.unlock()
		return cached
	_cache_mutex.unlock()
	var t := DaoDoTree.new()
	t._read(gd.file(MAP_FILE))
	_cache_mutex.lock()
	hit = _cache.get(key)
	if hit is Array and is_same(((hit as Array)[0] as WeakRef).get_ref(), gd):
		var winner: DaoDoTree = (hit as Array)[1] as DaoDoTree
		_cache_mutex.unlock()
		return winner
	_sweep_wr(_cache)
	_cache[key] = [weakref(gd), t]
	_cache_mutex.unlock()
	return t


func _read(d: Dictionary) -> void:
	baseline = str(d.get("baseline", ""))
	for n in d.get("nodes", []):
		var id: int = int(n.id)
		var rec: Dictionary = (n as Dictionary).duplicate(true)
		rec["id"] = id
		rec["links"] = []
		if not rec.has("name"):
			rec["name"] = (
				"Đạo văn" if str(rec.kind) == "small" else "Road" if str(rec.kind) == "road" else str(rec.kind)
			)
		if rec.has("cap"):
			rec["cap"] = int(rec.cap)
		var parts: PackedStringArray = str(rec.get("area", "exact")).split(":")
		match parts[0]:
			"el": rec["area_kind"] = AREA_ELEMENT
			"var": rec["area_kind"] = AREA_VARIANT
			"border": rec["area_kind"] = AREA_BORDER
			"chaos": rec["area_kind"] = AREA_CHAOS
			_: rec["area_kind"] = AREA_EXACT
		rec["area_ids"] = Array(parts.slice(1))
		rec["gated"] = str(rec.get("gate", "")) == "chaos"
		nodes[id] = rec
		var eff_s: String = str(rec.get("effect", ""))
		if eff_s != "":
			_effect_nodes[id] = eff_s
		if rec.has("mods"):
			var p_stats := PackedStringArray()
			var p_vals := PackedFloat64Array()
			for m in rec.mods:
				var sc: Variant = m.get("scope", null)
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					p_stats.append(str(m.stat))
					p_vals.append(float(m.value))
			if not p_stats.is_empty():
				_fast_plain_mods[id] = [str(rec.get("area", "exact")), rec, p_stats, p_vals]
	for e in d.get("edges", []):
		var a: int = int(e[0])
		var b: int = int(e[1])
		nodes[a].links.append(b)
		nodes[b].links.append(a)
	for k in d.get("starts", {}):
		starts[str(k)] = int(d.starts[k])
		start_of[int(d.starts[k])] = str(k)
	_build_csr()


func _build_csr() -> void:
	_native_tree = null
	_native_bake_attempted = false
	_units_arr_gd_id = 0
	_units_arr_frozen = false
	_units_arr_reg = null
	_units_arr_labels = null
	_units_arr_dict = {}
	_units_arr_dict_size = -1
	_units_arr_all_cached = false
	_units_arr.resize(0)
	var n_nodes: int = nodes.size()
	_node_count = n_nodes
	_idx_to_id.resize(n_nodes)
	_node_flags.resize(n_nodes)
	_node_mod_w.resize(n_nodes)
	_node_area_idx.resize(n_nodes)
	_node_has_effect.resize(n_nodes)
	_area_defs = []
	_id_to_idx_dict = {}
	_has_chaos_area = false
	var area_map: Dictionary = {}
	var area_el_map: Dictionary = {}
	var area_var_map: Dictionary = {}
	var area_el_names := PackedStringArray()
	var area_var_names := PackedStringArray()
	var area_kinds := PackedInt32Array()
	var area_arg0 := PackedInt32Array()
	var area_arg1 := PackedInt32Array()
	var min_id: int = 1 << 30
	var max_id: int = -1
	var idx: int = 0
	var total_edges: int = 0
	var total_grants: int = 0
	var total_plain_mods: int = 0
	for raw_id in nodes:
		var id: int = int(raw_id)
		if id < min_id: min_id = id
		if id > max_id: max_id = id
		_idx_to_id[idx] = id
		var rec: Dictionary = nodes[id]
		var fl: int = (1 if bool(rec.get("gated", false)) else 0) | (2 if (rec.has("cap") and int(rec["cap"]) > 0) else 0)
		_node_flags[idx] = fl
		_node_has_effect[idx] = 1 if _effect_nodes.has(id) else 0
		var mw: float = 0.0
		if rec.has("mods"):
			for m in rec.mods:
				mw += float(m.get("w", 0.0))
		_node_mod_w[idx] = mw
		var ak: String = str(rec.get("area", "exact"))
		var ai_v: Variant = area_map.get(ak)
		var ai: int
		if ai_v != null:
			ai = int(ai_v)
		else:
			ai = _area_defs.size()
			area_map[ak] = ai
			var akind: int = int(rec.get("area_kind", AREA_EXACT))
			var aids: Array = rec.get("area_ids", [])
			var s0: String = str(aids[0]) if aids.size() >= 1 else ""
			var s1: String = str(aids[1]) if aids.size() >= 2 else ""
			_area_defs.append([akind, s0, s1])
			area_kinds.append(akind)
			if akind == AREA_ELEMENT:
				var e0i: int = int(area_el_map.get(s0, -1))
				if e0i < 0:
					e0i = area_el_names.size()
					area_el_map[s0] = e0i
					area_el_names.append(s0)
				area_arg0.append(e0i)
				area_arg1.append(-1)
			elif akind == AREA_BORDER:
				var b0i: int = int(area_el_map.get(s0, -1))
				if b0i < 0:
					b0i = area_el_names.size()
					area_el_map[s0] = b0i
					area_el_names.append(s0)
				var b1i: int = int(area_el_map.get(s1, -1))
				if b1i < 0:
					b1i = area_el_names.size()
					area_el_map[s1] = b1i
					area_el_names.append(s1)
				area_arg0.append(b0i)
				area_arg1.append(b1i)
			elif akind == AREA_VARIANT:
				var vi: int = int(area_var_map.get(s0, -1))
				if vi < 0:
					vi = area_var_names.size()
					area_var_map[s0] = vi
					area_var_names.append(s0)
				area_arg0.append(vi)
				area_arg1.append(-1)
			else:
				if akind == AREA_CHAOS:
					_has_chaos_area = true
				area_arg0.append(-1)
				area_arg1.append(-1)
		_node_area_idx[idx] = ai
		total_edges += (rec.links as Array).size()
		if rec.has("grants"):
			total_grants += (rec.grants as Dictionary).size()
		var pm_v: Variant = _fast_plain_mods.get(id)
		if pm_v != null:
			total_plain_mods += ((pm_v as Array)[2] as PackedStringArray).size()
		idx += 1
	_area_kind = area_kinds
	_area_arg0 = area_arg0
	_area_arg1 = area_arg1
	_area_el_names = area_el_names
	_area_var_names = area_var_names
	if n_nodes > 0 and min_id >= 0 and max_id <= 65536:
		_use_dense_id = true
		_max_id = max_id
		_id_to_idx.resize(max_id + 1)
		_id_to_idx.fill(-1)
		_id_has_effect.resize(max_id + 1)
		_id_has_effect.fill(0)
		for i in n_nodes:
			var nid_i: int = _idx_to_id[i]
			_id_to_idx[nid_i] = i
			if _node_has_effect[i] != 0:
				_id_has_effect[nid_i] = 1
	else:
		_use_dense_id = false
		_max_id = -1
		_id_to_idx.resize(0)
		_id_has_effect.resize(0)
		for i in n_nodes:
			_id_to_idx_dict[_idx_to_id[i]] = i
	_adj_off.resize(n_nodes + 1)
	_adj_dst.resize(total_edges)
	_grant_off.resize(n_nodes + 1)
	_grant_val.resize(total_grants)
	_mod_off.resize(n_nodes + 1)
	_mod_stat_idx.resize(total_plain_mods)
	_mod_val.resize(total_plain_mods)
	var stat_to_idx: Dictionary = {}
	var stat_names := PackedStringArray()
	var e_pos: int = 0
	var g_pos: int = 0
	var m_pos: int = 0
	for i in n_nodes:
		var nid: int = _idx_to_id[i]
		_adj_off[i] = e_pos
		var rec: Dictionary = nodes[nid]
		for nb in rec.links:
			var nbi: int = int(nb)
			var nb_idx: int = (
				_id_to_idx[nbi]
				if (_use_dense_id and nbi >= 0 and nbi <= _max_id)
				else int(_id_to_idx_dict.get(nbi, -1))
			)
			if nb_idx >= 0:
				_adj_dst[e_pos] = nb_idx
				e_pos += 1
		_grant_off[i] = g_pos
		if rec.has("grants"):
			var gr: Dictionary = rec.grants
			for gid in gr:
				_grant_val[g_pos] = float(gr[gid])
				g_pos += 1
		_mod_off[i] = m_pos
		var pm_v: Variant = _fast_plain_mods.get(nid)
		if pm_v != null:
			var pk: Array = pm_v as Array
			var p_stats: PackedStringArray = pk[2]
			var p_vals: PackedFloat64Array = pk[3]
			for k in p_stats.size():
				var st: String = p_stats[k]
				var sidx: int = int(stat_to_idx.get(st, -1))
				if sidx < 0:
					sidx = stat_names.size()
					stat_to_idx[st] = sidx
					stat_names.append(st)
				_mod_stat_idx[m_pos] = sidx
				_mod_val[m_pos] = p_vals[k]
				m_pos += 1
	_adj_off[n_nodes] = e_pos
	_adj_dst.resize(e_pos)
	_grant_off[n_nodes] = g_pos
	_grant_val.resize(g_pos)
	_mod_off[n_nodes] = m_pos
	_mod_stat_idx.resize(m_pos)
	_mod_val.resize(m_pos)
	_plain_stat_names = stat_names
	_path_gen = 0
	_bfs_stamp.resize(n_nodes); _bfs_stamp.fill(0); _bfs_dist.resize(n_nodes); _bfs_queue.resize(n_nodes)
	_rev_stamp.resize(n_nodes); _rev_stamp.fill(0); _rev_dist.resize(n_nodes); _rev_queue.resize(n_nodes)
	_meet_nodes.resize(n_nodes); _dag_stamp.resize(n_nodes); _dag_stamp.fill(0)
	_dag_nodes.resize(n_nodes); _dp_val.resize(n_nodes); _dp_parent.resize(n_nodes)
	for nid_ro in nodes:
		var r: Dictionary = nodes[nid_ro]
		if r.has("links"): (r.links as Array).make_read_only()
		if r.has("area_ids"): (r.area_ids as Array).make_read_only()
		if r.has("mods"):
			for m_ro in r.mods:
				if m_ro is Dictionary: (m_ro as Dictionary).make_read_only()
			(r.mods as Array).make_read_only()
		if r.has("grants") and r.grants is Dictionary: (r.grants as Dictionary).make_read_only()
		r.make_read_only()
	for pm_ro in _fast_plain_mods.values(): (pm_ro as Array).make_read_only()
	for ad_ro in _area_defs: (ad_ro as Array).make_read_only()
	nodes.make_read_only(); starts.make_read_only(); start_of.make_read_only()
	_fast_plain_mods.make_read_only(); _effect_nodes.make_read_only()
	_area_defs.make_read_only(); _id_to_idx_dict.make_read_only()


## Lazily bakes and returns this tree's persistent [code]NativeDaoDoTree[/code] handle, or [code]null[/code]
func _get_native_tree() -> RefCounted:
	if not _WorldSimBackend.is_native_dao_do_tree_available():
		return null
	_state_mutex.lock()
	if _native_tree != null:
		var cached_nt: RefCounted = _native_tree
		_state_mutex.unlock()
		return cached_nt
	if _native_bake_attempted or _node_count <= 0:
		_state_mutex.unlock()
		return null
	_native_bake_attempted = true
	var nt: RefCounted = _WorldSimBackend.new_dao_do_tree()
	if nt == null:
		_state_mutex.unlock()
		return null
	var desc := {
		"node_count": _node_count, "area_count": _area_defs.size(), "stat_count": _plain_stat_names.size(),
		"idx_to_id": _idx_to_id, "adj_off": _adj_off, "adj_dst": _adj_dst,
		"node_flags": _node_flags, "node_mod_w": _node_mod_w, "node_area_idx": _node_area_idx,
		"grant_off": _grant_off, "grant_val": _grant_val, "mod_off": _mod_off,
		"mod_stat_idx": _mod_stat_idx, "mod_val": _mod_val, "node_has_effect": _node_has_effect,
	}
	if not _WorldSimBackend.dao_do_bake(nt, desc):
		var err: String = str(nt.call(&"get_error"))
		_state_mutex.unlock()
		push_error("DaoDoTree: NativeDaoDoTree.bake failed: %s" % err)
		return null
	_native_tree = nt
	_state_mutex.unlock()
	return nt


## Computes the dense area-scale vector matching [method _area_scale_by_idx] bit-for-bit across all tree areas.
func _compute_area_scales(lc: LinhCan, gd: GameData, gate: bool) -> PackedFloat64Array:
	var n_areas: int = _area_kind.size()
	var scales := PackedFloat64Array()
	scales.resize(n_areas)
	if n_areas == 0:
		return scales
	var fx: Dictionary = gd.element_effects()
	var base_owned: float = float(fx.tree_scale_base)
	var base_absent: float = float(fx.absent_element_tree_scale)
	var els: Dictionary = lc.elements
	var vars: Dictionary = lc.variants
	var has_vars: bool = not vars.is_empty()
	var road: Dictionary = lc.road
	var has_road: bool = not road.is_empty()
	var n_el: int = _area_el_names.size()
	var el_scales := PackedFloat64Array()
	el_scales.resize(n_el)
	var el_names: PackedStringArray = _area_el_names
	if not has_vars and not has_road:
		for ei in n_el:
			var e: String = el_names[ei]
			var ev: Variant = els.get(e)
			el_scales[ei] = (base_owned + float(ev) / 100.0) if ev != null else base_absent
	else:
		var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {}) if has_vars else {}
		for ei in n_el:
			var e: String = el_names[ei]
			var owned: bool = els.has(e)
			var best: float = (
				(float(els[e]) if owned else float(vars.get(e, 0.0))) + (float(road.get(e, 0.0)) if has_road else 0.0)
			)
			if has_vars:
				for v in vars:
					var vp: Variant = parents.get(v)
					if vp is Array and (vp as Array).has(e):
						owned = true
						var vs: String = v if v is String else str(v)
						var vp_val: float = (
							(float(els[vs]) if els.has(vs) else float(vars.get(vs, 0.0)))
							+ (float(road.get(vs, 0.0)) if has_road else 0.0)
						)
						if vp_val > best:
							best = vp_val
			el_scales[ei] = (base_owned if owned else base_absent) + best / 100.0
	var akinds: PackedInt32Array = _area_kind
	var arg0: PackedInt32Array = _area_arg0
	var arg1: PackedInt32Array = _area_arg1
	var var_names: PackedStringArray = _area_var_names
	for ai in n_areas:
		var k: int = akinds[ai]
		if k == AREA_ELEMENT:
			scales[ai] = el_scales[arg0[ai]]
		elif k == AREA_BORDER:
			scales[ai] = (el_scales[arg0[ai]] + el_scales[arg1[ai]]) / 2.0
		elif k == AREA_VARIANT:
			if not has_vars and not has_road:
				var vid_s: String = var_names[arg0[ai]]
				var ev_v: Variant = els.get(vid_s)
				scales[ai] = base_absent + (float(ev_v) / 100.0 if ev_v != null else 0.0)
			else:
				var vid: String = var_names[arg0[ai]]
				var v_owned: bool = vars.has(vid)
				var v_pur: float = (
					(float(els[vid]) if els.has(vid) else float(vars.get(vid, 0.0)))
					+ (float(road.get(vid, 0.0)) if has_road else 0.0)
				)
				scales[ai] = (base_owned if v_owned else base_absent) + v_pur / 100.0
		elif k == AREA_CHAOS:
			if has_vars and vars.has(CHAOS):
				scales[ai] = base_owned + lc.purity(CHAOS) / 100.0
			elif gate:
				scales[ai] = base_owned + lc.purity(lc.weakest_element(gd)) / 100.0
			elif not has_vars and not has_road and not els.has(CHAOS):
				scales[ai] = base_absent
			else:
				scales[ai] = base_absent + lc.purity(CHAOS) / 100.0
		else:
			scales[ai] = 1.0
	return scales


## Returns [units_by_stat_idx, all_cached] for [param gd] / [param ucache] (mutex-guarded).
func _units_for_plain_stats(gd: GameData, ucache: Dictionary) -> Array:
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	var reg: Variant = gd.registry
	var labels: Variant = gd.file("character_stat_labels")
	_state_mutex.lock()
	if gid == _units_arr_gd_id and is_same(ucache, _units_arr_dict) and ucache.size() == _units_arr_dict_size:
		if (_units_arr_frozen and is_frz) or (is_same(_units_arr_reg, reg) and is_same(_units_arr_labels, labels)):
			var hit_pack: Array = [_units_arr, _units_arr_all_cached]
			_state_mutex.unlock()
			return hit_pack
	_state_mutex.unlock()
	var n_stats: int = _plain_stat_names.size()
	var arr := PackedFloat64Array()
	arr.resize(n_stats)
	var names: PackedStringArray = _plain_stat_names
	var all_cached: bool = true
	for i in n_stats:
		var st: String = names[i]
		var u_v: Variant = ucache.get(st)
		if u_v != null:
			arr[i] = float(u_v)
		else:
			all_cached = false
			arr[i] = 1.0 / gd.stat_precision(st)
	_state_mutex.lock()
	_units_arr_gd_id = gid; _units_arr_frozen = is_frz
	_units_arr_reg = reg; _units_arr_labels = labels
	_units_arr_dict = ucache; _units_arr_dict_size = ucache.size()
	_units_arr_all_cached = all_cached; _units_arr = arr
	_state_mutex.unlock()
	return [arr, all_cached]


## The node record, or {}.
func node(node_id: int) -> Dictionary:
	return nodes.get(node_id, {})


## Ids of nodes adjacent to [param node_id].
func neighbors(node_id: int) -> Array:
	return node(node_id).get("links", [])


## The start ids a root may pick: an element start per owned base element, a variant start per owned variant that
func starts_for(lc: LinhCan, gd: GameData) -> Array:
	var out: Array = []
	for e in gd.element_cycle():
		if lc.elements.has(e) and starts.has(e):
			out.append(int(starts[e]))
	for def in gd.variant_defs():
		if lc.variants.has(def.id) and starts.has(str(def.id)):
			out.append(int(starts[str(def.id)]))
	return out


## An NPC's start (rule 3): the start of its highest-purity element or variant, ties in generating-cycle order, base
func npc_start(lc: LinhCan, gd: GameData) -> int:
	var best: int = -1
	var best_p: float = -1.0
	for sid in starts_for(lc, gd):
		var p: float = lc.purity(str(start_of[sid]))
		if p > best_p:
			best_p = p
			best = sid
	return best


## The character's start node: the first open node that is a start it may hold, or -1.
func start_of_character(c: Character) -> int:
	for a in c.tree_nodes:
		if start_of.has(int(a)):
			return int(a)
	return -1


## Rule 3: true if the root may enter the Chaos land: it holds Primordial Chaos, or owns all five base elements each
func gate_open(lc: LinhCan, gd: GameData) -> bool:
	if lc.variants.has(CHAOS):
		return true
	var need: float = float(gd.tree_config().chaos_gate_purity)
	for e in gd.element_cycle():
		if not lc.elements.has(e) or lc.purity(e) <= need:
			return false
	return true


## True if the character may reach this node: it exists and is not behind a closed Chaos gate.
func accessible(c: Character, node_id: int, gd: GameData) -> bool:
	var nd: Dictionary = node(node_id)
	if nd.is_empty():
		return false
	return not bool(nd.gated) or gate_open(c.linh_can, gd)


## Unopened, reachable nodes adjacent to the character's open nodes, by id.
func frontier(c: Character, gd: GameData) -> Array:
	var open: Dictionary = {}
	for a in c.tree_nodes:
		open[int(a)] = true
	var seen: Dictionary = {}
	var gate: bool = gate_open(c.linh_can, gd)
	for a in c.tree_nodes:
		for nb in neighbors(int(a)):
			if not open.has(nb) and (gate or not bool(nodes[nb].gated)):
				seen[nb] = true
	var out: Array = seen.keys()
	out.sort()
	return out


## Rule 16: the realm a node needs, or -1: a capability notable needs `cap_realm_min` (Core Formation).
func realm_min(node_id: int, gd: GameData) -> int:
	return int(gd.tree_config().cap_realm_min) if int(node(node_id).get("cap", 0)) > 0 else -1


## Checks every allocation rule. Returns {ok, reason}.
func can_allocate(c: Character, node_id: int, gd: GameData) -> Dictionary:
	if not nodes.has(node_id):
		return {"ok": false, "reason": "no such đạo văn #%d" % node_id}
	if c.tree_nodes.has(node_id):
		return {"ok": false, "reason": "already open"}
	if c.tree_points <= 0:
		return {"ok": false, "reason": "no unspent points"}
	if not accessible(c, node_id, gd):
		return {
			"ok": false,
			"reason":
			(
				"the Chaos land opens only to Primordial Chaos or five elements above %s"
				% LinhCan.fmt(float(gd.tree_config().chaos_gate_purity))
			)
		}
	var rmin: int = realm_min(node_id, gd)
	if rmin >= 0 and c.realm_index < rmin:
		return {"ok": false, "reason": "a capability notable needs %s" % gd.realm(rmin).get("name", "?")}
	var cap_id: int = int(node(node_id).get("cap", 0))
	if cap_id > 0:
		var rival: int = rival_capability_conflict(c, gd, cap_id)
		if rival > 0:
			var rname: String = str(
				gd.capability(rival).get("name_en", gd.capability(rival).get("name", "#%d" % rival))
			)
			return {"ok": false, "reason": "mutually exclusive with held capability %s (#%d)" % [rname, rival]}
	var adjacent: bool = false
	for nb in neighbors(node_id):
		if c.tree_nodes.has(nb):
			adjacent = true
			break
	if not adjacent:
		return {"ok": false, "reason": "not connected to an open đạo văn (use 'tree go %d')" % node_id}
	return {"ok": true, "reason": ""}


## Opens [param node_id] for [param c] after [method can_allocate]: spends 1 point, raises purity on a road (rule 4),
func open_node(c: Character, node_id: int, gd: GameData) -> Dictionary:
	var nd: Dictionary = node(node_id)
	c.tree_nodes.append(node_id)
	c.tree_points -= 1
	var gained: Dictionary = {}
	if nd.has("grants"):
		var rp: float = float(gd.tree_config().road_purity)
		for id in nd.grants:
			var amount: float = float(nd.grants[id]) * rp
			c.linh_can.add_road_purity(gd, str(id), amount)
			gained[str(id)] = amount
	var cap: int = int(nd.get("cap", 0))
	if cap > 0:
		c.grant_capability(cap)
	return {"road": gained, "cap": cap}


## Returns the Linh Thạch cost to unallocate one connectivity-safe Đạo Đồ node at [param c]'s realm (`MP-16`).
static func respec_cost_lt(c: Character, gd: GameData = null) -> int:
	if c == null:
		return 0
	var arr: Array = RESPEC_COST_LT_BY_REALM
	if gd != null and gd.registry != null and gd.registry.has_file(SideTree.DATA_FILE):
		var raw: Variant = gd.file(SideTree.DATA_FILE).get("respec_cost_lt_by_realm", null)
		if raw is Array and not (raw as Array).is_empty():
			arr = raw as Array
	var r: int = clampi(int(c.realm_index), 0, arr.size() - 1)
	return maxi(0, int(arr[r]))


## Checks whether [param node_id] can be safely unallocated from [param c] without disconnecting the
## remaining Đạo Đồ subgraph from [method start_of_character] (BFS connectivity check) or orphaning
## an allocated Cluster Mastery (`MP-16`). Returns `{ok, reason, reason_code, cost_lt}`.
func can_unallocate_node(c: Character, node_id: int, gd: GameData = null) -> Dictionary:
	if c == null:
		return {"ok": false, "reason": "No character available.", "reason_code": "no_character", "cost_lt": 0}
	if not nodes.has(node_id):
		return {"ok": false, "reason": "No such đạo văn #%d." % node_id, "reason_code": "unknown_node", "cost_lt": 0}
	if not c.tree_nodes.has(node_id):
		return {"ok": false, "reason": "Dao mark #%d is not allocated." % node_id, "reason_code": "not_allocated", "cost_lt": 0}
	var start_id: int = start_of_character(c)
	if start_id < 0 and not c.tree_nodes.is_empty():
		start_id = int(c.tree_nodes[0])
	if node_id == start_id:
		return {
			"ok": false,
			"reason": "The starting Dao Source cannot be unallocated.",
			"reason_code": "root_node",
			"cost_lt": 0
		}
	# Check Cluster Mastery dependency: do not orphan a cluster mastery if this is its last open notable
	var nd: Dictionary = nodes[node_id] as Dictionary
	if nd.has("grants") and not Dictionary(nd.get("grants", {})).is_empty() and gd == null:
		return {
			"ok": false,
			"reason": "GameData is required to unallocate a road node carrying purity grants.",
			"reason_code": "missing_game_data",
			"cost_lt": 0
		}
	if nd.has("cluster") and nd["cluster"] != null and str(nd.get("kind", "")) == "notable":
		var cid: int = int(nd["cluster"])
		var ckey: String = str(cid)
		if c.dao_do_masteries.has(ckey):
			var other_notable: bool = false
			for raw_oid in c.tree_nodes:
				var oid: int = int(raw_oid)
				if oid == node_id or not nodes.has(oid):
					continue
				var ond: Dictionary = nodes[oid] as Dictionary
				if ond.has("cluster") and ond["cluster"] != null and int(ond["cluster"]) == cid and str(ond.get("kind", "")) == "notable":
					other_notable = true
					break
			if not other_notable:
				return {
					"ok": false,
					"reason": "Cluster #%d holds an active Mastery requiring this notable." % cid,
					"reason_code": "would_orphan_mastery",
					"cost_lt": 0
				}
	# BFS connectivity check from start_id over (c.tree_nodes \ {node_id})
	var remain_set: Dictionary = {}
	for raw_id in c.tree_nodes:
		var aid: int = int(raw_id)
		if aid != node_id:
			remain_set[aid] = true
	if start_id >= 0 and remain_set.has(start_id):
		var visited: Dictionary = {start_id: true}
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for raw_nb in neighbors(cur):
				var nb: int = int(raw_nb)
				if remain_set.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
		var disconnected: int = remain_set.size() - visited.size()
		if disconnected > 0:
			return {
				"ok": false,
				"reason": "Unallocating #%d would disconnect %d downstream Dao mark(s)." % [node_id, disconnected],
				"reason_code": "would_disconnect",
				"disconnected": disconnected,
				"cost_lt": 0
			}
	return {"ok": true, "reason": "", "reason_code": "", "cost_lt": respec_cost_lt(c, gd)}


## Atomically consumes [param count] unreserved respec pills (`tay_mach_dan`) owned by [param c] in [param db].
## Never partially consumes stacks if total unreserved quantity is below [param count] (no quality gate).
static func _consume_respec_pills(c: Character, db: WorldDB, count: int) -> bool:
	if count <= 0:
		return true
	if c == null or db == null or c.id == "":
		return false
	var stacks: Array = []
	var avail: int = 0
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("reserved", false)) or bool(it.get("consigned", false)) or it.get("destroyed_year", null) != null:
			continue
		var tpl: String = str(it.get("template", ""))
		var q: int = int(it.get("qty", 0))
		if str(it.get("kind", "")) == "pill" and RESPEC_PILL_IDS.has(tpl) and q >= 1:
			stacks.append(it)
			avail += q
	if avail < count:
		return false
	stacks.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var rem: int = count
	for raw_st in stacks:
		if rem <= 0:
			break
		var it: Dictionary = raw_st as Dictionary
		var iid: String = str(it.get("id", ""))
		var q: int = int(it.get("qty", 0))
		var take: int = mini(q, rem)
		if take <= 0:
			continue
		rem -= take
		if q > take:
			it["qty"] = q - take
			db.put("items", it)
		elif iid != "":
			db.remove("items", iid)
	return rem == 0


## Consumes one unreserved respec pill (`tay_mach_dan`) owned by [param c] in [param db] if available.
static func _consume_respec_pill(c: Character, db: WorldDB) -> bool:
	return _consume_respec_pills(c, db, 1)


## Unallocates one connectivity-safe Đạo Đồ leaf node [param node_id] for [param c], refunding `+1`
## point to `c.tree_points` and reversing road purity/unique capabilities. Charges either one
## unreserved *Tẩy Mạch Đan* (`use_pill = true`; fails closed with `no_respec_pill` if none held)
## or `respec_cost_lt(c, gd)` through `MoneyLedger.player_pay(..., "burn_respec")`.
func unallocate_node(
	c: Character, node_id: int, gd: GameData = null, db: WorldDB = null, use_pill: bool = false
) -> Dictionary:
	var chk: Dictionary = can_unallocate_node(c, node_id, gd)
	if not bool(chk.get("ok", false)):
		return chk
	var fee_lt: int = int(chk.get("cost_lt", 0))
	var paid_with_pill: bool = false
	if use_pill:
		if not _consume_respec_pill(c, db):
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
				"reason": "Unallocating this Dao mark costs %d linh thạch; you have %d." % [fee_lt, c.linh_thach],
				"reason_code": "insufficient_linh_thach",
				"cost_lt": fee_lt
			}
		if db != null:
			MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
		else:
			c.linh_thach -= fee_lt
	var nd: Dictionary = nodes[node_id] as Dictionary
	c.tree_nodes.erase(node_id)
	c.tree_points += 1
	if nd.has("grants") and gd != null and c.linh_can != null:
		var rp: float = float(gd.tree_config().road_purity)
		for id in nd.grants:
			var eid: String = str(id)
			var amount: float = float(nd.grants[id]) * rp
			c.linh_can.add_road_purity(gd, eid, -amount)
			if float(c.linh_can.road.get(eid, 0.0)) < 1e-6:
				c.linh_can.road.erase(eid)
				c.linh_can.recompute_derived(gd)
	var cap: int = int(nd.get("cap", 0))
	if cap > 0 and c.capabilities.has(cap):
		var kept_elsewhere: bool = false
		for raw_oid in c.tree_nodes:
			var oid: int = int(raw_oid)
			if nodes.has(oid) and int((nodes[oid] as Dictionary).get("cap", 0)) == cap:
				kept_elsewhere = true
				break
		if not kept_elsewhere:
			c.capabilities.erase(cap)
	var line: String = (
		"Unallocated Dao mark %s (+1 pt, used Tẩy Mạch Đan)." % str(nd.get("name", "#%d" % node_id))
		if paid_with_pill
		else (
			"Unallocated Dao mark %s (+1 pt, -%d linh thạch)." % [str(nd.get("name", "#%d" % node_id)), fee_lt]
			if fee_lt > 0
			else "Unallocated Dao mark %s (+1 pt)." % str(nd.get("name", "#%d" % node_id))
		)
	)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"node_id": node_id,
		"refunded_points": 1,
		"cost_lt": fee_lt,
		"paid_with_pill": paid_with_pill,
		"points_left": c.tree_points,
		"lines": [line]
	}


static func _side_tree_cfg(gd: GameData) -> Dictionary:
	if gd != null and gd.registry != null and gd.registry.has_file(SideTree.DATA_FILE):
		return gd.file(SideTree.DATA_FILE)
	return {}


## Returns the configured subtree respec linear-to-concave knee multiplier (`respec_subtree_cap_mult` in
## `dao_do_side_trees.json`, default `RESPEC_SUBTREE_MAX_NODES_BILLED` = 10).
static func subtree_respec_cap_mult(gd: GameData = null) -> int:
	var cap_mult: int = RESPEC_SUBTREE_MAX_NODES_BILLED
	var raw_cap: Variant = _side_tree_cfg(gd).get("respec_subtree_cap_mult", null)
	if raw_cap != null and int(raw_cap) > 0:
		cap_mult = int(raw_cap)
	return cap_mult


## Returns the smooth concave Linh Thạch fee for respecing a subtree of [param node_count] nodes
## (`Council P1-3`, `Opus P2-4`, standing ruling `scale-without-caps.md`).
## Scales linearly at `respec_cost_lt(c, gd)` per node up to `knee = subtree_respec_cap_mult(gd)` (default 10),
## then continues growing smoothly and strictly monotonically with bulk savings:
## `roundi((knee + log_scale * log(1.0 + extra / log_div) + linear_tail * extra) * unit)` where `extra = node_count - knee`.
static func subtree_respec_cost_lt(c: Character, node_count: int, gd: GameData = null) -> int:
	if c == null or node_count <= 0:
		return 0
	var unit: int = respec_cost_lt(c, gd)
	if unit <= 0:
		return 0
	var knee: int = subtree_respec_cap_mult(gd)
	if node_count <= knee:
		return node_count * unit
	var cfg: Dictionary = _side_tree_cfg(gd)
	var log_scale: float = float(cfg.get("respec_subtree_log_scale", RESPEC_SUBTREE_LOG_SCALE))
	var log_div: float = maxf(1e-6, float(cfg.get("respec_subtree_log_div", RESPEC_SUBTREE_LOG_DIV)))
	var linear_tail: float = float(cfg.get("respec_subtree_linear_tail", RESPEC_SUBTREE_LINEAR_TAIL))
	var extra: float = float(node_count - knee)
	var eff_nodes: float = float(knee) + log_scale * log(1.0 + extra / log_div) + linear_tail * extra
	return maxi(knee * unit + 1, roundi(eff_nodes * float(unit)))


## Returns the uncapped concave Tẩy Mạch Đan pill count to respec a subtree of [param pruned_nodes] marks
## (`Opus P2-4`, `scale-without-caps.md`): `1` for 1–4, `2` for 5–8, `3` for 9–12, then grows smoothly
## via `ceil(knee/4) + floori(log(1.0 + float(pruned_nodes - knee) / pill_log_div))` with no hard ceiling.
static func subtree_respec_pill_cost(pruned_nodes: int, gd: GameData = null) -> int:
	if pruned_nodes <= 0:
		return 0
	var cfg: Dictionary = _side_tree_cfg(gd)
	var pill_knee: int = maxi(4, int(cfg.get("respec_subtree_pill_knee", RESPEC_SUBTREE_PILL_KNEE)))
	if pruned_nodes <= pill_knee:
		return ceili(float(pruned_nodes) / 4.0)
	var pill_log_div: float = maxf(1e-6, float(cfg.get("respec_subtree_pill_log_div", RESPEC_SUBTREE_PILL_LOG_DIV)))
	var base_pills: int = ceili(float(pill_knee) / 4.0)
	return base_pills + floori(log(1.0 + float(pruned_nodes - pill_knee) / pill_log_div))


## Previews pruning the connected Đạo Đồ branch rooted at [param root_node_id] (`Council P1-3`).
## Computes the exact minimal set `P` (including [param root_node_id] and every node disconnected from
## [method start_of_character] upon removing [param root_node_id]), any Cluster Masteries orphaned by `P`,
## and the realm-capped Linh Thạch fee. Never mutates [param c].
func preview_respec_subtree(
	c: Character, root_node_id: int, gd: GameData = null, unallocate_orphaned_masteries: bool = true
) -> Dictionary:
	if c == null:
		return {"ok": false, "reason": "No character available.", "reason_code": "no_character", "cost_lt": 0}
	if not nodes.has(root_node_id):
		return {"ok": false, "reason": "No such đạo văn #%d." % root_node_id, "reason_code": "unknown_node", "cost_lt": 0}
	if not c.tree_nodes.has(root_node_id):
		return {"ok": false, "reason": "Dao mark #%d is not allocated." % root_node_id, "reason_code": "not_allocated", "cost_lt": 0}
	var start_id: int = start_of_character(c)
	if start_id < 0 and not c.tree_nodes.is_empty():
		start_id = int(c.tree_nodes[0])
	if root_node_id == start_id:
		return {
			"ok": false,
			"reason": "The starting Dao Source cannot be unallocated.",
			"reason_code": "root_node",
			"cost_lt": 0
		}
	# Build open set without root_node_id and run BFS from start_id to find surviving connected component.
	var open_set: Dictionary = {}
	var remain_set: Dictionary = {}
	for raw_id in c.tree_nodes:
		var aid: int = int(raw_id)
		open_set[aid] = true
		if aid != root_node_id:
			remain_set[aid] = true
	var visited: Dictionary = {}
	if start_id >= 0 and remain_set.has(start_id):
		visited[start_id] = true
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for raw_nb in neighbors(cur):
				var nb: int = int(raw_nb)
				if remain_set.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
	var to_remove: Array[int] = []
	for raw_oid in open_set.keys():
		var oid: int = int(raw_oid)
		if not visited.has(oid):
			to_remove.append(oid)
	to_remove.sort()
	# Require GameData before pruning any grant-bearing road node so road purity cannot be duplicated.
	if gd == null:
		for raw_rid in to_remove:
			var rid: int = int(raw_rid)
			if nodes.has(rid):
				var rnd: Dictionary = nodes[rid] as Dictionary
				if rnd.has("grants") and not Dictionary(rnd.get("grants", {})).is_empty():
					return {
						"ok": false,
						"reason": "GameData is required to respec a subtree containing road purity grants.",
						"reason_code": "missing_game_data",
						"nodes_to_remove": to_remove,
						"cost_lt": 0
					}
	# Identify Cluster Masteries that would have 0 remaining notables in `visited`.
	var orphaned_clusters: Array[int] = []
	if not c.dao_do_masteries.is_empty():
		var surviving_notable_clusters: Dictionary = {}
		for raw_vid in visited.keys():
			var vid: int = int(raw_vid)
			if not nodes.has(vid):
				continue
			var vnd: Dictionary = nodes[vid] as Dictionary
			if vnd.has("cluster") and vnd["cluster"] != null and str(vnd.get("kind", "")) == "notable":
				surviving_notable_clusters[int(vnd["cluster"])] = true
		for raw_ck in c.dao_do_masteries.keys():
			var ck_s: String = str(raw_ck).strip_edges()
			if not ck_s.is_valid_int():
				continue
			var cid: int = ck_s.to_int()
			if not surviving_notable_clusters.has(cid):
				orphaned_clusters.append(cid)
		orphaned_clusters.sort()
		if not orphaned_clusters.is_empty():
			if not unallocate_orphaned_masteries:
				return {
					"ok": false,
					"reason":
					(
						"Pruning #%d would orphan %d active Cluster Mastery allocation(s)."
						% [root_node_id, orphaned_clusters.size()]
					),
					"reason_code": "would_orphan_mastery",
					"orphaned_mastery_clusters": orphaned_clusters,
					"nodes_to_remove": to_remove,
					"cost_lt": 0
				}
			if gd == null:
				return {
					"ok": false,
					"reason": "GameData is required to unallocate orphaned Cluster Mastery allocation(s).",
					"reason_code": "missing_game_data",
					"orphaned_mastery_clusters": orphaned_clusters,
					"nodes_to_remove": to_remove,
					"cost_lt": 0
				}
			if not DaoDoMastery.data(gd).is_empty() and not DaoDoMastery.allow_reallocate(gd):
				return {
					"ok": false,
					"reason":
					(
						"Cluster Mastery reallocation is disabled; cannot unallocate %d orphaned Cluster Mastery allocation(s)."
						% orphaned_clusters.size()
					),
					"reason_code": "reallocate_disabled",
					"orphaned_mastery_clusters": orphaned_clusters,
					"nodes_to_remove": to_remove,
					"cost_lt": 0
				}
			for raw_ocid in orphaned_clusters:
				var mchk: Dictionary = DaoDoMastery.can_unallocate_mastery(c, int(raw_ocid), gd, self)
				if not bool(mchk.get("ok", false)):
					return mchk
	var unit_lt: int = respec_cost_lt(c, gd)
	var knee_lt: int = subtree_respec_cap_mult(gd) * unit_lt
	var node_cost_lt: int = subtree_respec_cost_lt(c, to_remove.size(), gd)
	var mastery_cost_lt: int = (
		DaoDoMastery.reallocate_cost_lt(c, gd) * orphaned_clusters.size()
		if (gd != null and not orphaned_clusters.is_empty())
		else 0
	)
	var cost_lt: int = node_cost_lt + mastery_cost_lt
	var pill_cost: int = subtree_respec_pill_cost(to_remove.size(), gd)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"root_node_id": root_node_id,
		"nodes_to_remove": to_remove,
		"refunded_points": to_remove.size(),
		"orphaned_mastery_clusters": orphaned_clusters,
		"node_cost_lt": node_cost_lt,
		"mastery_cost_lt": mastery_cost_lt,
		"cost_lt": cost_lt,
		"unit_cost_lt": unit_lt,
		"cap_cost_lt": knee_lt,
		"knee_cost_lt": knee_lt,
		"pill_cost": pill_cost,
	}


## Unallocates the entire connected branch/prunable subtree rooted at [param root_node_id] (`Council P1-3`),
## guaranteeing the remaining graph stays connected to [method start_of_character]. Charges either
## `subtree_respec_pill_cost(pruned_nodes)` unreserved *Tẩy Mạch Đan* (`1` for 1–4 marks, `2` for 5–8,
## `3` for 9+, no quality gate; fails closed atomically with `no_respec_pill`) or the realm-capped
## Linh Thạch fee (`subtree_respec_cost_lt` + orphaned Cluster Mastery reallocation fees).
func respec_subtree(
	c: Character,
	root_node_id: int,
	gd: GameData = null,
	db: WorldDB = null,
	use_pill: bool = false,
	unallocate_orphaned_masteries: bool = true
) -> Dictionary:
	var prev: Dictionary = preview_respec_subtree(c, root_node_id, gd, unallocate_orphaned_masteries)
	if not bool(prev.get("ok", false)):
		return prev
	var to_remove: Array = Array(prev.get("nodes_to_remove", []))
	var orphaned_clusters: Array = Array(prev.get("orphaned_mastery_clusters", []))
	var fee_lt: int = int(prev.get("cost_lt", 0))
	var pills_needed: int = int(prev.get("pill_cost", subtree_respec_pill_cost(to_remove.size(), gd)))
	var paid_with_pill: bool = false
	var pills_used: int = 0
	if use_pill:
		if not _consume_respec_pills(c, db, pills_needed):
			return {
				"ok": false,
				"reason":
				(
					"Respecing this %d-mark branch requires %d unreserved Tẩy Mạch Đan."
					% [to_remove.size(), pills_needed]
				),
				"reason_code": "no_respec_pill",
				"cost_lt": fee_lt,
				"pill_cost": pills_needed
			}
		paid_with_pill = true
		pills_used = pills_needed
		fee_lt = 0
	elif fee_lt > 0:
		if c.linh_thach < fee_lt:
			return {
				"ok": false,
				"reason":
				(
					"Respecing this %d-mark branch costs %d linh thạch; you have %d."
					% [to_remove.size(), fee_lt, c.linh_thach]
				),
				"reason_code": "insufficient_linh_thach",
				"cost_lt": fee_lt
			}
		if db != null:
			MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
		else:
			c.linh_thach -= fee_lt
	var remove_set: Dictionary = {}
	for raw_rid in to_remove:
		remove_set[int(raw_rid)] = true
	var kept_nodes: Array = []
	for raw_aid in c.tree_nodes:
		var aid: int = int(raw_aid)
		if not remove_set.has(aid):
			kept_nodes.append(aid)
	c.tree_nodes = kept_nodes
	c.tree_points += to_remove.size()
	# Reverse road purity grants and unique capabilities across all pruned nodes.
	var road_dirty: bool = false
	var removed_caps: Array[int] = []
	for raw_rid in to_remove:
		var rid: int = int(raw_rid)
		if not nodes.has(rid):
			continue
		var nd: Dictionary = nodes[rid] as Dictionary
		if nd.has("grants") and gd != null and c.linh_can != null:
			var rp: float = float(gd.tree_config().road_purity)
			for gid in nd.grants:
				var eid: String = str(gid)
				var amount: float = float(nd.grants[gid]) * rp
				c.linh_can.add_road_purity(gd, eid, -amount)
				if float(c.linh_can.road.get(eid, 0.0)) < 1e-6:
					c.linh_can.road.erase(eid)
					road_dirty = true
		var cap: int = int(nd.get("cap", 0))
		if cap > 0 and not removed_caps.has(cap):
			removed_caps.append(cap)
	if road_dirty and gd != null and c.linh_can != null:
		c.linh_can.recompute_derived(gd)
	for cap in removed_caps:
		if not c.capabilities.has(cap):
			continue
		var kept_elsewhere: bool = false
		for raw_oid in c.tree_nodes:
			var oid: int = int(raw_oid)
			if nodes.has(oid) and int((nodes[oid] as Dictionary).get("cap", 0)) == cap:
				kept_elsewhere = true
				break
		if not kept_elsewhere:
			c.capabilities.erase(cap)
	var unalloc_masteries: Array = []
	if unallocate_orphaned_masteries and not orphaned_clusters.is_empty():
		for raw_cid in orphaned_clusters:
			var cid: int = int(raw_cid)
			var ckey: String = str(cid)
			if c.dao_do_masteries.has(ckey):
				var mid: String = str(c.dao_do_masteries[ckey])
				c.dao_do_masteries.erase(ckey)
				unalloc_masteries.append({"cluster_id": cid, "mastery_id": mid})
	var root_nd: Dictionary = nodes[root_node_id] as Dictionary
	var root_name: String = str(root_nd.get("name", "#%d" % root_node_id))
	var cost_lbl: String = (
		"used %d× Tẩy Mạch Đan" % pills_used
		if paid_with_pill
		else ("-%d linh thạch" % fee_lt if fee_lt > 0 else "0 linh thạch")
	)
	var lines: Array = [
		"Respeced Đạo Đồ branch from %s: %d mark(s) refunded (+%d pts, %s)."
		% [root_name, to_remove.size(), to_remove.size(), cost_lbl]
	]
	if not unalloc_masteries.is_empty():
		lines.append("Auto-unallocated %d orphaned Cluster Mastery slot(s)." % unalloc_masteries.size())
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"root_node_id": root_node_id,
		"removed_nodes": to_remove,
		"refunded_points": to_remove.size(),
		"unallocated_masteries": unalloc_masteries,
		"cost_lt": fee_lt,
		"paid_with_pill": paid_with_pill,
		"pills_used": pills_used,
		"points_left": c.tree_points,
		"lines": lines,
	}


## Distance in unopened nodes from the open set to every reachable node.
func distances(c: Character, gd: GameData) -> Dictionary:
	var dist: Dictionary = {}
	var queue: Array = []
	var gate: bool = gate_open(c.linh_can, gd)
	var rmin: int = int(gd.tree_config().cap_realm_min)
	for a in c.tree_nodes:
		dist[int(a)] = 0
		queue.append(int(a))
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for nb in neighbors(cur):
			if dist.has(nb):
				continue
			var nd: Dictionary = nodes[nb]
			if bool(nd.gated) and not gate:
				continue
			if c.realm_index < rmin and int(nd.get("cap", 0)) > 0:
				continue
			dist[nb] = int(dist[cur]) + 1
			queue.append(nb)
	return dist


## Rule 3: the shortest route from the open set to [param target], inclusive. Among equally short routes it takes the
func path_to(c: Character, gd: GameData, target: int) -> Array:
	var target_idx: int = (
		_id_to_idx[target]
		if (_use_dense_id and target >= 0 and target <= _max_id)
		else int(_id_to_idx_dict.get(target, -1))
	)
	if target_idx < 0:
		return []
	var gate: bool = gate_open(c.linh_can, gd)
	var cfg: Dictionary = gd.tree_config()
	var rmin: int = int(cfg.cap_realm_min)
	var below_cap: bool = c.realm_index < rmin
	var block_mask: int = (0 if gate else 1) | (2 if below_cap else 0)
	var node_flags: PackedByteArray = _node_flags
	if (node_flags[target_idx] & block_mask) != 0:
		return []
	if c.tree_nodes.is_empty():
		return []
	var nt: RefCounted = _get_native_tree()
	if nt != null:
		var open_arr := PackedInt32Array(c.tree_nodes)
		var area_scales: PackedFloat64Array = _compute_area_scales(c.linh_can, gd, gate)
		var native_path: PackedInt32Array = _WorldSimBackend.dao_do_path_to(
			nt, open_arr, target, block_mask, area_scales, float(cfg.road_purity), float(cfg.purity_price)
		)
		return Array(native_path)
	_path_mutex.lock()
	var gd_path: Array = _path_to_gd(c, gd, target, target_idx, gate, cfg, block_mask, node_flags)
	_path_mutex.unlock()
	return gd_path


func _path_to_gd(
	c: Character,
	gd: GameData,
	target: int,
	target_idx: int,
	gate: bool,
	cfg: Dictionary,
	block_mask: int,
	node_flags: PackedByteArray
) -> Array:
	_path_gen += 1
	if _path_gen >= 0x7FFFFFF0:
		_bfs_stamp.fill(0)
		_rev_stamp.fill(0)
		_dag_stamp.fill(0)
		_path_gen = 1
	var gen: int = _path_gen
	# Read-only CSR/node arrays may be aliased in locals (zero CoW); mutated scratch arrays are written directly on self.
	var adj_off: PackedInt32Array = _adj_off
	var adj_dst: PackedInt32Array = _adj_dst
	# Seed forward frontier from open set.
	var f_head: int = 0
	var f_tail: int = 0
	var use_dense: bool = _use_dense_id
	var max_id: int = _max_id
	var id_to_idx: PackedInt32Array = _id_to_idx
	for a in c.tree_nodes:
		var ai: int = int(a)
		var ai_idx: int = (
			id_to_idx[ai] if (use_dense and ai >= 0 and ai <= max_id) else int(_id_to_idx_dict.get(ai, -1))
		)
		if ai_idx < 0:
			continue
		if ai_idx == target_idx:
			return []
		if _bfs_stamp[ai_idx] != gen:
			_bfs_stamp[ai_idx] = gen
			_bfs_dist[ai_idx] = 0
			_bfs_queue[f_tail] = ai_idx
			f_tail += 1
	if f_tail == 0:
		return []
	# Seed backward frontier from target_idx and run level-synchronous Bidirectional BFS.
	_rev_stamp[target_idx] = gen
	_rev_dist[target_idx] = 0
	_rev_queue[0] = target_idx
	var b_head: int = 0
	var b_tail: int = 1
	var d_f: int = 0
	var d_b: int = 0
	var meet_len: int = 0
	var meet_depth_f: int = -1
	var target_dist: int = -1
	while f_head < f_tail and b_head < b_tail:
		if (f_tail - f_head) <= (b_tail - b_head):
			var level_end: int = f_tail
			d_f += 1
			while f_head < level_end:
				var cur: int = _bfs_queue[f_head]
				f_head += 1
				for e_idx in range(adj_off[cur], adj_off[cur + 1]):
					var nb: int = adj_dst[e_idx]
					if _bfs_stamp[nb] == gen or (block_mask != 0 and (node_flags[nb] & block_mask) != 0):
						continue
					_bfs_stamp[nb] = gen
					_bfs_dist[nb] = d_f
					if _rev_stamp[nb] == gen and _rev_dist[nb] == d_b:
						_meet_nodes[meet_len] = nb
						meet_len += 1
					else:
						_bfs_queue[f_tail] = nb
						f_tail += 1
		else:
			var level_end: int = b_tail
			d_b += 1
			while b_head < level_end:
				var cur: int = _rev_queue[b_head]
				b_head += 1
				for e_idx in range(adj_off[cur], adj_off[cur + 1]):
					var nb: int = adj_dst[e_idx]
					if _rev_stamp[nb] == gen:
						continue
					if _bfs_stamp[nb] == gen and _bfs_dist[nb] == d_f:
						_rev_stamp[nb] = gen
						_rev_dist[nb] = d_b
						_meet_nodes[meet_len] = nb
						meet_len += 1
						continue
					if block_mask != 0 and (node_flags[nb] & block_mask) != 0:
						continue
					_rev_stamp[nb] = gen
					_rev_dist[nb] = d_b
					_rev_queue[b_tail] = nb
					b_tail += 1
		if meet_len > 0:
			meet_depth_f = d_f
			target_dist = d_f + d_b
			break
	if target_dist < 0:
		return []
	if target_dist == 1:
		return [target]
	# Reconstruct exact shortest-path DAG layers 1..target_dist from the meeting layer `meet_depth_f`.
	var layer_lo := PackedInt32Array()
	var layer_hi := PackedInt32Array()
	layer_lo.resize(target_dist + 1)
	layer_hi.resize(target_dist + 1)
	layer_lo[meet_depth_f] = 0
	layer_hi[meet_depth_f] = meet_len
	for i in meet_len:
		var mn: int = _meet_nodes[i]
		_dag_stamp[mn] = gen
		_dag_nodes[i] = mn
	var dag_len: int = meet_len
	# Walk downward from meet_depth_f to 1 (nodes on shortest paths to open_set).
	for d in range(meet_depth_f, 1, -1):
		var want: int = d - 1
		var next_lo: int = dag_len
		var lo: int = layer_lo[d]
		var hi: int = layer_hi[d]
		for k in range(lo, hi):
			var cur: int = _dag_nodes[k]
			var e_start: int = adj_off[cur]
			var e_end: int = adj_off[cur + 1]
			while e_start < e_end:
				var nb: int = adj_dst[e_start]
				e_start += 1
				if _dag_stamp[nb] != gen and _bfs_stamp[nb] == gen and _bfs_dist[nb] == want:
					_dag_stamp[nb] = gen
					_dag_nodes[dag_len] = nb
					dag_len += 1
		layer_lo[want] = next_lo
		layer_hi[want] = dag_len
	# Walk upward from meet_depth_f to target_dist (nodes on shortest paths to target_idx), setting _bfs_dist = d + 1.
	for d in range(meet_depth_f, target_dist):
		var next_d: int = d + 1
		var want_rev: int = target_dist - next_d
		var next_lo: int = dag_len
		var lo: int = layer_lo[d]
		var hi: int = layer_hi[d]
		for k in range(lo, hi):
			var cur: int = _dag_nodes[k]
			var e_start: int = adj_off[cur]
			var e_end: int = adj_off[cur + 1]
			while e_start < e_end:
				var nb: int = adj_dst[e_start]
				e_start += 1
				if _dag_stamp[nb] != gen and _rev_stamp[nb] == gen and _rev_dist[nb] == want_rev:
					_dag_stamp[nb] = gen
					_bfs_dist[nb] = next_d
					_dag_nodes[dag_len] = nb
					dag_len += 1
		layer_lo[next_d] = next_lo
		layer_hi[next_d] = dag_len
	# Forward DP over the pruned shortest-path DAG using dense arrays and zero-alloc ancestor tie-break.
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var road_purity: float = float(cfg.road_purity)
	var purity_price: float = float(cfg.purity_price)
	var area_scales := PackedFloat64Array()
	area_scales.resize(_area_defs.size())
	area_scales.fill(-1e30)
	var lc: LinhCan = c.linh_can
	var node_mod_w: PackedFloat64Array = _node_mod_w
	var node_area_idx: PackedInt32Array = _node_area_idx
	var grant_off: PackedInt32Array = _grant_off
	var grant_val: PackedFloat64Array = _grant_val
	var idx_to_id: PackedInt32Array = _idx_to_id
	for d in range(1, target_dist + 1):
		var prev_d: int = d - 1
		var lo: int = layer_lo[d]
		var hi: int = layer_hi[d]
		for k in range(lo, hi):
			var u: int = _dag_nodes[k]
			var value: float = 0.0
			var mw: float = node_mod_w[u]
			if mw != 0.0:
				var ai: int = node_area_idx[u]
				var sc: float = area_scales[ai]
				if sc < -1e20:
					sc = _area_scale_by_idx(ai, lc, gd, fx, parents, gate)
					area_scales[ai] = sc
				value = mw * sc
			var gs: int = grant_off[u]
			var ge: int = grant_off[u + 1]
			while gs < ge:
				value += grant_val[gs] * road_purity * purity_price
				gs += 1
			if d == 1:
				_dp_val[u] = value
				_dp_parent[u] = -1
				continue
			var chosen_val: float = 0.0
			var chosen_nb: int = -1
			var e_start: int = adj_off[u]
			var e_end: int = adj_off[u + 1]
			while e_start < e_end:
				var nb: int = adj_dst[e_start]
				e_start += 1
				if _dag_stamp[nb] != gen or _bfs_dist[nb] != prev_d:
					continue
				var cand_val: float = _dp_val[nb] + value
				if chosen_nb < 0:
					chosen_val = cand_val
					chosen_nb = nb
				elif not is_equal_approx(cand_val, chosen_val):
					if cand_val > chosen_val:
						chosen_val = cand_val
						chosen_nb = nb
				else:
					var pa: int = nb
					var pb: int = chosen_nb
					var da: int = pa
					var db_i: int = pb
					while pa != pb:
						da = pa
						db_i = pb
						pa = _dp_parent[pa]
						pb = _dp_parent[pb]
					if idx_to_id[da] < idx_to_id[db_i]:
						chosen_val = cand_val
						chosen_nb = nb
			_dp_val[u] = chosen_val
			_dp_parent[u] = chosen_nb
	var out: Array = []
	out.resize(target_dist)
	var cur_p: int = target_idx
	for step in range(target_dist - 1, -1, -1):
		out[step] = idx_to_id[cur_p]
		cur_p = _dp_parent[cur_p]
	return out


func _area_scale_by_idx(ai: int, lc: LinhCan, gd: GameData, fx: Dictionary, parents: Dictionary, gate: bool) -> float:
	var adef: Array = _area_defs[ai]
	match int(adef[0]):
		AREA_ELEMENT:
			return _element_scale_cached(str(adef[1]), lc, fx, parents)
		AREA_VARIANT:
			var vid: String = str(adef[1])
			return _rate(lc.variants.has(vid), lc.purity(vid), fx)
		AREA_BORDER:
			return (_element_scale_cached(str(adef[1]), lc, fx, parents) + _element_scale_cached(str(adef[2]), lc, fx, parents)) / 2.0
		AREA_CHAOS:
			if lc.variants.has(CHAOS):
				return _rate(true, lc.purity(CHAOS), fx)
			if gate:
				return _rate(true, lc.purity(lc.weakest_element(gd)), fx)
			return _rate(false, lc.purity(CHAOS), fx)
	return 1.0


func _node_value_cached(
	lc: LinhCan,
	gd: GameData,
	node_id: int,
	fx: Dictionary,
	parents: Dictionary,
	gate: bool,
	road_purity: float,
	purity_price: float,
	scales: Dictionary
) -> float:
	var nd: Dictionary = nodes[node_id]
	var total: float = 0.0
	if nd.has("mods"):
		for m in nd.mods:
			total += float(m.w)
		var ak: String = str(nd.get("area", "exact"))
		var sc: float
		if scales.has(ak):
			sc = float(scales[ak])
		else:
			sc = _node_scale_cached(nd, lc, gd, fx, parents, gate)
			scales[ak] = sc
		total *= sc
	if nd.has("grants"):
		for gid in nd.grants:
			total += float(nd.grants[gid]) * road_purity * purity_price
	return total


func _node_scale_cached(
	nd: Dictionary, lc: LinhCan, gd: GameData, fx: Dictionary, parents: Dictionary, gate: bool
) -> float:
	return node_scale_for(nd, lc, gd, fx, parents, gate)


## Public rule-4 area scale multiplier for node record [param nd] given precomputed [param fx],
func node_scale_for(
	nd: Dictionary, lc: LinhCan, gd: GameData, fx: Dictionary, parents: Dictionary, gate: bool
) -> float:
	match int(nd.get("area_kind", AREA_EXACT)):
		AREA_ELEMENT:
			return _element_scale_cached(str(nd.area_ids[0]), lc, fx, parents)
		AREA_VARIANT:
			return _rate(lc.variants.has(str(nd.area_ids[0])), lc.purity(str(nd.area_ids[0])), fx)
		AREA_BORDER:
			return (_element_scale_cached(str(nd.area_ids[0]), lc, fx, parents) + _element_scale_cached(str(nd.area_ids[1]), lc, fx, parents)) / 2.0
		AREA_CHAOS:
			if lc.variants.has(CHAOS):
				return _rate(true, lc.purity(CHAOS), fx)
			if gate:
				return _rate(true, lc.purity(lc.weakest_element(gd)), fx)
			return _rate(false, lc.purity(CHAOS), fx)
	return 1.0


## Returns the authored held Effect name hosted by [param node_id], or null if the node has no effect.
func effect_name_for_node(node_id: int) -> Variant:
	return _effect_nodes.get(node_id)


static func _element_scale_cached(e: String, lc: LinhCan, fx: Dictionary, parents: Dictionary) -> float:
	var owned: bool = lc.elements.has(e)
	var best: float = lc.purity(e)
	for v in lc.variants.keys():
		if parents.get(v, []).has(e):
			owned = true
			best = maxf(best, lc.purity(str(v)))
	return _rate(owned, best, fx)


static func _better(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a.value), float(b.value)):
		return float(a.value) > float(b.value)
	return a.path < b.path


## A node's value for this character in W, used to break route ties: its lines' prices (the content's W) times the
func node_value(c: Character, gd: GameData, node_id: int) -> float:
	var nd: Dictionary = node(node_id)
	var total: float = 0.0
	for m in nd.get("mods", []):
		total += float(m.w)
	total *= node_scale(node_id, c.linh_can, gd)
	if nd.has("grants"):
		var cfg: Dictionary = gd.tree_config()
		for id in nd.grants:
			total += float(nd.grants[id]) * float(cfg.road_purity) * float(cfg.purity_price)
	return total


## Rule 4: the multiplier on a node's bonuses. Starts, roads, keystones and the hub are exact; an element land's Dao
func node_scale(node_id: int, lc: LinhCan, gd: GameData) -> float:
	var nd: Dictionary = node(node_id)
	var fx: Dictionary = gd.element_effects()
	match int(nd.get("area_kind", AREA_EXACT)):
		AREA_ELEMENT:
			return element_scale(str(nd.area_ids[0]), lc, gd)
		AREA_VARIANT:
			return _rate(lc.variants.has(str(nd.area_ids[0])), lc.purity(str(nd.area_ids[0])), fx)
		AREA_BORDER:
			return (element_scale(str(nd.area_ids[0]), lc, gd) + element_scale(str(nd.area_ids[1]), lc, gd)) / 2.0
		AREA_CHAOS:
			return chaos_scale(lc, gd)
	return 1.0


## An element land's multiplier: the owned rate on the higher of the element's purity and a held child variant's
func element_scale(e: String, lc: LinhCan, gd: GameData) -> float:
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var owned: bool = lc.elements.has(e)
	var best: float = lc.purity(e)
	for v in lc.variants.keys():
		if parents.get(v, []).has(e):
			owned = true
			best = maxf(best, lc.purity(str(v)))
	return _rate(owned, best, fx)


## The Chaos land's multiplier (rule 4): Chaos purity at the owned rate for a Chaos root; a root that passed the gate
func chaos_scale(lc: LinhCan, gd: GameData) -> float:
	var fx: Dictionary = gd.element_effects()
	if lc.variants.has(CHAOS):
		return _rate(true, lc.purity(CHAOS), fx)
	if gate_open(lc, gd):
		return _rate(true, lc.purity(lc.weakest_element(gd)), fx)
	return _rate(false, lc.purity(CHAOS), fx)


static func _rate(owned: bool, p: float, fx: Dictionary) -> float:
	return (float(fx.tree_scale_base) if owned else float(fx.absent_element_tree_scale)) + p / 100.0


## Every stat modifier from the character's open nodes, scaled: Array of {source, stat, value, scope}. scope is []
func collect_mods(c: Character, gd: GameData) -> Array:
	var out: Array = []
	var scales := {}  # one scale per land area in this call (an NPC's ~280 nodes sit in a handful of areas)
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var gate_checked: bool = false
	var gate: bool = false
	for a in c.tree_nodes:
		var nid: int = int(a)
		var lines: Array = _node_lines(nid)
		if lines.is_empty():
			continue
		var nd: Dictionary = nodes.get(nid, {})
		var ak: String = str(nd.get("area", "exact"))
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			if int(nd.get("area_kind", AREA_EXACT)) == AREA_CHAOS and not gate_checked:
				gate = gate_open(lc, gd)
				gate_checked = true
			scale = _node_scale_cached(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		for m in lines:
			out.append({"source": m.source, "stat": m.stat, "value": float(m.value) * scale, "scope": m.scope})
	return out


## Direct fast path adding scaled tree modifiers straight into [param sheet] without intermediate dict allocations.
func add_mods_to_sheet(c: Character, gd: GameData, sheet: StatSheet) -> void:
	var scales := {}
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var gate_checked: bool = false
	var gate: bool = false
	for a in c.tree_nodes:
		var nid: int = int(a)
		var lines: Array = _node_lines(nid)
		if lines.is_empty():
			continue
		var nd: Dictionary = nodes.get(nid, {})
		var ak: String = str(nd.get("area", "exact"))
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			if int(nd.get("area_kind", AREA_EXACT)) == AREA_CHAOS and not gate_checked:
				gate = gate_open(lc, gd)
				gate_checked = true
			scale = _node_scale_cached(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		for m in lines:
			sheet.add_mod(m.source, m.stat, float(m.value) * scale, StatSheet.KIND_TREE, m.scope)


# A node's modifier lines before the land scale, built once: [{source, stat, value, scope}] (callers copy the scope).
func _node_lines(node_id: int) -> Array:
	_state_mutex.lock()
	if _lines_cache.has(node_id):
		var hit: Array = _lines_cache[node_id]
		_state_mutex.unlock()
		return hit
	_state_mutex.unlock()
	var nd: Dictionary = node(node_id)
	var out: Array = []
	if not nd.is_empty() and nd.has("mods"):
		for m in nd.mods:
			var entry := {
				"source": source_name(node_id), "stat": str(m.stat),
				"value": float(m.value), "scope": Array(m.get("scope", []))
			}
			entry.make_read_only()
			out.append(entry)
	out.make_read_only()
	_state_mutex.lock()
	if _lines_cache.has(node_id):
		var winner: Array = _lines_cache[node_id]
		_state_mutex.unlock()
		return winner
	_lines_cache[node_id] = out
	_state_mutex.unlock()
	return out


## The modifier source of a node: "Đạo Đồ: <name> #<id>" (rule 4).
func source_name(node_id: int) -> String:
	return "Đạo Đồ: %s #%d" % [node(node_id).get("name", "?"), node_id]


## Direct fast path adding scaled plain tree modifiers straight into numeric [param sheet] (zero dict/string allocs).
func add_mods_numeric(c: Character, gd: GameData, sheet: StatSheet) -> void:
	if c.tree_nodes.is_empty():
		return
	var nt: RefCounted = _get_native_tree()
	if nt != null:
		if _plain_stat_names.is_empty():
			return
		var lc_n: LinhCan = c.linh_can
		var gate_n: bool = false
		if _has_chaos_area and not lc_n.variants.has(CHAOS) and lc_n.elements.size() >= 5:
			gate_n = gate_open(lc_n, gd)
		var area_scales: PackedFloat64Array = _compute_area_scales(lc_n, gd, gate_n)
		var ucache_n: Dictionary = sheet.units_table()
		var units_pack: Array = _units_for_plain_stats(gd, ucache_n)
		var units_arr: PackedFloat64Array = units_pack[0]
		var all_cached: bool = bool(units_pack[1])
		var open_arr := PackedInt32Array(c.tree_nodes)
		var res: Dictionary = _WorldSimBackend.dao_do_sum_plain_mods(nt, open_arr, area_scales, units_arr)
		if not res.is_empty():
			var stat_idx_list: PackedInt32Array = res.stat_idx_list
			var q_sums: PackedInt64Array = res.q_sums
			if all_cached:
				sheet.add_quantized_plain_sums(_plain_stat_names, stat_idx_list, q_sums)
			else:
				sheet.add_quantized_plain_sums(_plain_stat_names, stat_idx_list, q_sums, units_arr)
			return
	var scales := {}
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var gate_checked: bool = false
	var gate: bool = false
	var fast_map: Dictionary = _fast_plain_mods
	for a in c.tree_nodes:
		var pack: Variant = fast_map.get(int(a))
		if pack == null:
			continue
		var pk: Array = pack as Array
		var ak: String = pk[0]
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			var nd: Dictionary = pk[1]
			if int(nd.get("area_kind", AREA_EXACT)) == AREA_CHAOS and not gate_checked:
				gate = gate_open(lc, gd)
				gate_checked = true
			scale = node_scale_for(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		sheet.add_numeric_packed(pk[2] as PackedStringArray, pk[3] as PackedFloat64Array, scale)


## The held Effects of the character's open nodes (keystones and crown notables), by effects.md name, in id order.
func held_effects(c: Character) -> Array:
	if _effect_nodes.is_empty() or c.tree_nodes.is_empty():
		return []
	var hit_ids := PackedInt32Array()
	if _use_dense_id:
		var eff_flags: PackedByteArray = _id_has_effect
		var max_id: int = _max_id
		for a in c.tree_nodes:
			var nid: int = int(a)
			if nid >= 0 and nid <= max_id and eff_flags[nid] != 0:
				hit_ids.append(nid)
	else:
		var eff_map: Dictionary = _effect_nodes
		for a in c.tree_nodes:
			var nid: int = int(a)
			if eff_map.has(nid):
				hit_ids.append(nid)
	if hit_ids.is_empty():
		return []
	var eff_names: Dictionary = _effect_nodes
	if hit_ids.size() == 1:
		return [eff_names[hit_ids[0]]]
	hit_ids.sort()
	var out: Array = []
	for nid in hit_ids:
		var es: String = eff_names[nid]
		if not out.has(es):
			out.append(es)
	return out


## True iff [param c] holds the Đạo Đồ Effect named [param effect_name] (base English name, stripping any
static func has_effect(
	c: Character, gd: GameData, effect_name: String, sheet: StatSheet = null, tree: DaoDoTree = null
) -> bool:
	if effect_name == "":
		return false
	if sheet != null and sheet.has_held_effect(effect_name):
		return true
	if c == null:
		return false
	if tree != null:
		for a in c.tree_nodes:
			var ename: Variant = tree.effect_name_for_node(int(a))
			if ename != null:
				var s: String = str(ename)
				if s == effect_name or s.split(" (")[0] == effect_name:
					return true
		return false
	if c.tree_nodes.is_empty() or gd == null or gd.registry == null or not gd.registry.has_file(MAP_FILE):
		return false
	for nid in _effect_node_ids(gd, effect_name):
		if c.tree_nodes.has(nid):
			return true
	return false


static func _effect_node_ids(gd: GameData, effect_name: String) -> Array:
	var gid: int = gd.get_instance_id()
	_cache_mutex.lock()
	var hit: Variant = _effect_nodes_by_name_cache.get(gid)
	if hit is Array and is_same(((hit as Array)[0] as WeakRef).get_ref(), gd):
		var cached_map: Dictionary = (hit as Array)[1] as Dictionary
		_cache_mutex.unlock()
		return Array(cached_map.get(effect_name, []))
	_cache_mutex.unlock()
	var by_name: Dictionary = {}
	var dm: Dictionary = gd.file(MAP_FILE)
	for raw_n in dm.get("nodes", []):
		if not (raw_n is Dictionary): continue
		var nd: Dictionary = raw_n as Dictionary
		var eff: String = str(nd.get("effect", ""))
		if eff == "": continue
		var base: String = eff.split(" (")[0]
		if not by_name.has(base): by_name[base] = []
		(by_name[base] as Array).append(int(nd.get("id", -1)))
	for arr_ro in by_name.values(): (arr_ro as Array).make_read_only()
	by_name.make_read_only()
	_cache_mutex.lock()
	hit = _effect_nodes_by_name_cache.get(gid)
	if hit is Array and is_same(((hit as Array)[0] as WeakRef).get_ref(), gd):
		var win_map: Dictionary = (hit as Array)[1] as Dictionary
		_cache_mutex.unlock()
		return Array(win_map.get(effect_name, []))
	_sweep_wr(_effect_nodes_by_name_cache)
	_effect_nodes_by_name_cache[gid] = [weakref(gd), by_name]
	_cache_mutex.unlock()
	return Array(by_name.get(effect_name, []))


## True iff capability [param cap_id] is suppressed by a held Đạo Đồ closing (currently Cap #20 Concealed Breath
static func is_capability_suppressed(
	c: Character, gd: GameData, cap_id: int, sheet: StatSheet = null, tree: DaoDoTree = null
) -> bool:
	if cap_id == CAP_CONCEALED_BREATH:
		return has_effect(c, gd, EFFECT_SUN_NEVER_SETS, sheet, tree)
	return false


## True iff [param c] holds capability [param cap_id] and it is not suppressed by any held Đạo Đồ closing.
static func can_capability_act(
	c: Character, gd: GameData, cap_id: int, sheet: StatSheet = null, tree: DaoDoTree = null
) -> bool:
	return c != null and c.has_capability(cap_id) and not is_capability_suppressed(c, gd, cap_id, sheet, tree)


## Returns capability IDs held by [param c] that are currently suppressed by a held Đạo Đồ closing.
static func suppressed_capabilities(
	c: Character, gd: GameData, sheet: StatSheet = null, tree: DaoDoTree = null
) -> Array[int]:
	var out: Array[int] = []
	if c == null:
		return out
	for raw_cid in c.capabilities:
		var cid: int = int(raw_cid)
		if is_capability_suppressed(c, gd, cid, sheet, tree) and not out.has(cid):
			out.append(cid)
	return out


## Returns the conflicting held/pending rival capability ID for [param cap_id] (e.g. #16 vs #17), or 0 if none.
static func rival_capability_conflict(c: Character, gd: GameData, cap_id: int, extra_caps: Array = []) -> int:
	if c == null or gd == null or cap_id <= 0:
		return 0
	var def: Dictionary = gd.capability(cap_id)
	if def.is_empty():
		return 0
	var rivals: Array = []
	for k in ["mutually_exclusive_with", "incompatible"]:
		for rv in Array(def.get(k, [])):
			var rid: int = int(rv)
			if rid > 0 and not rivals.has(rid):
				rivals.append(rid)
	for rid in rivals:
		if c.has_capability(rid) or extra_caps.has(rid):
			return rid
	return 0


## Human-readable reason why [param cap_id] is suppressed or blocked for [param c] (empty string if active/allowed).
static func capability_suppression_reason(
	c: Character, gd: GameData, cap_id: int, sheet: StatSheet = null, tree: DaoDoTree = null, extra_caps: Array = []
) -> String:
	if c == null or gd == null or cap_id <= 0:
		return ""
	if cap_id == CAP_CONCEALED_BREATH and has_effect(c, gd, EFFECT_SUN_NEVER_SETS, sheet, tree):
		return "Suppressed by Sun That Never Sets (Bất Lạc Nhật): Concealed Breath cannot act."
	var rival: int = rival_capability_conflict(c, gd, cap_id, extra_caps)
	if rival > 0:
		var rdef: Dictionary = gd.capability(rival)
		var rname: String = str(rdef.get("name_en", rdef.get("name", "#%d" % rival)))
		return "Mutually exclusive with %s (#%d)." % [rname, rival]
	return ""


## Bounded BFS neighbourhood preview within [param max_dist] points (default 9) of [param start_id]
func start_preview_9pt(
	start_id: int, lc: LinhCan, gd: GameData, max_dist: int = 9, families_cfg: Dictionary = {}
) -> Dictionary:
	var empty: Dictionary = {
		"radius": max_dist,
		"node_count": 0,
		"clusters": 0,
		"notables": [],
		"keystones": [],
		"stat_families": [],
		"summary": ""
	}
	if not nodes.has(start_id) or gd == null:
		return empty
	var gate: bool = gate_open(lc, gd) if lc != null else false
	var dist: Dictionary = {start_id: 0}
	var queue: Array[int] = [start_id]
	var head: int = 0
	var clusters_seen: Dictionary = {}
	var notables: Array = []  # [dist, id, name]
	var keystones: Array = []  # [dist, id, name]
	var stat_counts: Dictionary = {}
	var mark_count: int = 0
	var eff_families: Dictionary = families_cfg if not families_cfg.is_empty() else DEFAULT_STAT_FAMILIES
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		var d_cur: int = int(dist[cur])
		if d_cur >= max_dist:
			continue
		for nb in neighbors(cur):
			var nbi: int = int(nb)
			if dist.has(nbi) or not nodes.has(nbi):
				continue
			var nd: Dictionary = nodes[nbi]
			if bool(nd.get("gated", false)) and not gate:
				continue
			var d_next: int = d_cur + 1
			dist[nbi] = d_next
			queue.append(nbi)
			var k: String = str(nd.get("kind", "small"))
			if k in ["small", "notable", "keystone"]:
				mark_count += 1
			var cl: int = int(nd.get("cluster", -1))
			if cl >= 0:
				clusters_seen[cl] = true
			if k == "notable":
				notables.append([d_next, nbi, str(nd.get("name", "Notable"))])
			elif k == "keystone":
				keystones.append([d_next, nbi, str(nd.get("name", "Keystone"))])
			for m in Array(nd.get("mods", [])):
				var st: String = str((m as Dictionary).get("stat", ""))
				var fam: String = "craft"
				for fk in eff_families:
					if Array(eff_families[fk]).has(st):
						fam = str(fk)
						break
				stat_counts[fam] = int(stat_counts.get(fam, 0)) + 1
	notables.sort_custom(
		func(a: Array, b: Array) -> bool:
			return int(a[0]) < int(b[0]) if int(a[0]) != int(b[0]) else int(a[1]) < int(b[1])
	)
	keystones.sort_custom(
		func(a: Array, b: Array) -> bool:
			return int(a[0]) < int(b[0]) if int(a[0]) != int(b[0]) else int(a[1]) < int(b[1])
	)
	var notable_names: Array = []
	for item in notables.slice(0, 4):
		notable_names.append("%s (%d pts)" % [str(item[2]), int(item[0])])
	var keystone_names: Array = []
	for item in keystones.slice(0, 3):
		keystone_names.append("%s (%d pts)" % [str(item[2]), int(item[0])])
	var fam_pairs: Array = []
	for fk in stat_counts:
		fam_pairs.append([int(stat_counts[fk]), str(fk)])
	fam_pairs.sort_custom(
		func(a: Array, b: Array) -> bool:
			return int(a[0]) > int(b[0]) if int(a[0]) != int(b[0]) else str(a[1]) < str(b[1])
	)
	var top_fams: Array = []
	for fp in fam_pairs.slice(0, 3):
		top_fams.append(str(fp[1]).capitalize())
	var parts: PackedStringArray = [
		"Within %d pts: %d marks across %d clusters" % [max_dist, mark_count, clusters_seen.size()]
	]
	if not notable_names.is_empty():
		parts.append("Notables: " + ", ".join(PackedStringArray(notable_names.slice(0, 3))))
	if not keystone_names.is_empty():
		parts.append("Keystone: " + ", ".join(PackedStringArray(keystone_names)))
	if not top_fams.is_empty():
		parts.append("Focus: " + ", ".join(PackedStringArray(top_fams)))
	return {
		"radius": max_dist,
		"node_count": mark_count,
		"clusters": clusters_seen.size(),
		"notables": notable_names,
		"keystones": keystone_names,
		"stat_families": top_fams,
		"summary": " · ".join(parts),
	}


## Structured list of next Đạo Đồ point sources (`[{label, points}]`) for the D1 Points tooltip.
static func next_point_sources(gd: GameData, c: Character) -> Array:
	var out: Array = []
	if gd == null or c == null:
		return out
	var top: int = Ladder.clamp_level(gd, 1 << 20)
	var nxt: int = c.level_peak + 1
	if nxt > top:
		return out
	out.append({"label": "Level %d" % nxt, "points": 1})
	var lv: int = nxt
	while lv <= top and out.size() < 3:
		var extra: int = Ladder.points_total(gd, lv) - Ladder.points_total(gd, lv - 1)
		var r: int = Ladder.realm_of_level(gd, lv)
		if r != Ladder.realm_of_level(gd, lv - 1):
			out.append({"label": "%s breakthrough" % str(gd.realm(r).get("name", "?")), "points": extra})
		elif extra > 1:
			out.append({"label": gd.realm_label(r, Ladder.stage_of_level(gd, lv)), "points": extra - 1})
		lv += 1
	return out


## Human-readable bonus text for a node under a root.
func describe_mods(node_id: int, lc: LinhCan, gd: GameData) -> String:
	var nd: Dictionary = node(node_id)
	var scale: float = node_scale(node_id, lc, gd)
	var parts: PackedStringArray = []
	for m in nd.get("mods", []):
		var t: String = gd.format_mod(str(m.stat), float(m.value) * scale)
		if not Array(m.get("scope", [])).is_empty():
			t += " [%s]" % ",".join(PackedStringArray(Array(m.scope)))
		parts.append(t)
	if nd.has("grants"):
		var rp: float = float(gd.tree_config().road_purity)
		for id in nd.grants:
			parts.append("+%s %s purity" % [LinhCan.fmt(float(nd.grants[id]) * rp), gd.element_label(str(id))])
	for p in nd.get("pending", []):
		parts.append("(pending: %s)" % str(p.stat))
	var s: String = ", ".join(parts)
	if not is_equal_approx(scale, 1.0):
		s += "  (x%.2f from your root)" % scale
	if int(nd.get("cap", 0)) > 0:
		s += "  [capability: %s]" % gd.capability(int(nd.cap)).get("name", "?")
	if str(nd.get("effect", "")) != "":
		s += "  [Effect: %s]" % str(nd.effect)
	if str(nd.get("closes", "")) != "":
		s += "  [closes: %s]" % str(nd.closes)
	return s


## Visible Dao marks on the map (small, notable and keystone; starts and roads excluded; rule 1: 7,295).
func size() -> int:
	return nodes.values().filter(func(n): return str(n.kind) in ["small", "notable", "keystone"]).size()


## The next Đạo Đồ point sources from [param c]'s level peak (AC-KMD-56, AC-GL-04):
static func next_points_line(gd: GameData, c: Character) -> String:
	if gd == null or c == null:
		return ""
	var parts: PackedStringArray = []
	var top: int = Ladder.clamp_level(gd, 1 << 20)
	var nxt: int = c.level_peak + 1
	if nxt > top:
		return ""
	parts.append("level %d +1" % nxt)
	var lv: int = nxt
	while lv <= top and parts.size() < 3:
		var extra: int = Ladder.points_total(gd, lv) - Ladder.points_total(gd, lv - 1)
		var r: int = Ladder.realm_of_level(gd, lv)
		if r != Ladder.realm_of_level(gd, lv - 1):
			parts.append("%s breakthrough +%d" % [str(gd.realm(r).get("name", "?")), extra])
		elif extra > 1:
			parts.append("%s +%d" % [gd.realm_label(r, Ladder.stage_of_level(gd, lv)), extra - 1])
		lv += 1
	return "Next: " + ", ".join(parts)
