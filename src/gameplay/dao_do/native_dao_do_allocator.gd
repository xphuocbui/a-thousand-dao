class_name NativeDaoDoAllocator
extends RefCounted
## Thin ADR-0015-safe GDScript adapter for the native C++17 [code]DaoDoAllocator[/code] GDExtension.

const _MAX_CACHE_ENTRIES: int = 64
const _SMALL_TREE_EDGE_CHECK_LIMIT: int = 64

const _KIND_TO_BYTE := {"start": 0, "road": 1, "small": 2, "notable": 3, "keystone": 4}

# Shared build-profile flags (must match native/fight_core/src/dao_do_allocator.h).
const PROF_ACTIVE: int = 1 << 0
const PROF_FORBID_KEYSTONES: int = 1 << 1
const PROF_LIMIT_ONE_KEYSTONE: int = 1 << 2
const PROF_MULTI_COMPANION: int = 1 << 3
const PROF_HAS_COMPANION: int = 1 << 4
const PROF_HAS_HEAL: int = 1 << 5
const PROF_HAS_CURSE: int = 1 << 6
const PROF_HAS_STATUS: int = 1 << 7
const PROF_HAS_WARD: int = 1 << 8
const PROF_HAS_RESERVE: int = 1 << 9
const PROF_HAS_BUILD_ARTS: int = 1 << 10
const PROF_KS_NO_BLOCK: int = 1 << 11
const PROF_KS_NO_EVADE: int = 1 << 12
const PROF_KS_HAS_HP_COST: int = 1 << 13
const PROF_KS_HEAVY_GEAR: int = 1 << 14
const PROF_KS_HAS_EXPOSED: int = 1 << 15
const PROF_KS_HAS_BURN: int = 1 << 16
const PROF_KS_HAS_WOOD_BUFF: int = 1 << 17
const PROF_KS_HAS_WOOD_DEBUFF: int = 1 << 18
const PROF_KS_HAS_ICE: int = 1 << 19
const PROF_KS_ALL_SWORD: int = 1 << 20
const PROF_KS_HAS_TALISMAN: int = 1 << 21
const PROF_KS_HAS_SONG: int = 1 << 22
const PROF_KS_HAS_FORMATION: int = 1 << 23
const PROF_KS_HAS_PILL: int = 1 << 24
const PROF_KS_HAS_SET: int = 1 << 25
const PROF_KS_HEAVY_HEAL: int = 1 << 26
const PROF_KS_MANY_ARTS: int = 1 << 27
const PROF_BOOST_SYNERGY_KS: int = 1 << 28
const PROF_CLOSED_BLOCK: int = 1 << 29
const PROF_CLOSED_EVADE: int = 1 << 30
const PROF_CLOSED_CRIT: int = 1 << 31
const PROF_CLOSED_WARD: int = 1 << 32
const PROF_CLOSED_HEAL: int = 1 << 33
const PROF_CLOSED_ART_SPEED: int = 1 << 34
const PROF_KS_HAS_WATER_STACK: int = 1 << 35
const PROF_KS_HAS_WATER_BUFF: int = 1 << 36

const MECH_COMPANION: int = 1 << 0
const MECH_HEAL: int = 1 << 1
const MECH_CURSE: int = 1 << 2
const MECH_STATUS: int = 1 << 3
const MECH_WARD: int = 1 << 4
const MECH_RESERVE: int = 1 << 5

const NSTAT_BLOCK: int = 1 << 0
const NSTAT_EVADE: int = 1 << 1
const NSTAT_CRIT: int = 1 << 2
const NSTAT_WARD: int = 1 << 3
const NSTAT_HEAL: int = 1 << 4
const NSTAT_ART_SPEED: int = 1 << 5
const NSTAT_EMPTY_NOTABLE: int = 1 << 6

const KS_NEVER_GREEDY: int = 1 << 0

# Canonical 32-bit combat tag bitmask (covering all 31 dao_do_map scoped tags + aliases).
const TAG_METAL: int = 1 << 0
const TAG_WOOD: int = 1 << 1
const TAG_WATER: int = 1 << 2
const TAG_FIRE: int = 1 << 3
const TAG_EARTH: int = 1 << 4
const TAG_ICE: int = 1 << 5
const TAG_THUNDER: int = 1 << 6
const TAG_WIND: int = 1 << 7
const TAG_LIGHT: int = 1 << 8
const TAG_DARK: int = 1 << 9
const TAG_CHAOS: int = 1 << 10
const TAG_PHYSICAL: int = 1 << 11
const TAG_SWORD: int = 1 << 12
const TAG_BOW: int = 1 << 13
const TAG_PALM: int = 1 << 14
const TAG_TALISMAN: int = 1 << 15
const TAG_FORMATION: int = 1 << 16
const TAG_PILL: int = 1 << 17
const TAG_QUICK: int = 1 << 18
const TAG_SLOW: int = 1 << 19
const TAG_BUFF: int = 1 << 20
const TAG_DEBUFF: int = 1 << 21
const TAG_OVER_TIME: int = 1 << 22
const TAG_BURN: int = 1 << 23
const TAG_POISON: int = 1 << 24
const TAG_CURSE: int = 1 << 25
const TAG_COMPANION: int = 1 << 26
const TAG_SONG: int = 1 << 27
const TAG_SOUL: int = 1 << 28
const TAG_WARD: int = 1 << 29
const TAG_HEAL: int = 1 << 30

const TAG_BITS := {
	"kim": TAG_METAL, "metal": TAG_METAL,
	"moc": TAG_WOOD, "wood": TAG_WOOD,
	"thuy": TAG_WATER, "water": TAG_WATER,
	"hoa": TAG_FIRE, "fire": TAG_FIRE,
	"tho": TAG_EARTH, "earth": TAG_EARTH,
	"bang": TAG_ICE, "ice": TAG_ICE, "cold": TAG_ICE, "frost": TAG_ICE,
	"loi": TAG_THUNDER, "thunder": TAG_THUNDER, "lightning": TAG_THUNDER,
	"phong": TAG_WIND, "wind": TAG_WIND, "force": TAG_WIND,
	"quang": TAG_LIGHT, "light": TAG_LIGHT,
	"am": TAG_DARK, "dark": TAG_DARK, "darkness": TAG_DARK, "shadow": TAG_DARK,
	"hon_don": TAG_CHAOS, "chaos": TAG_CHAOS,
	"phys": TAG_PHYSICAL, "physical": TAG_PHYSICAL,
	"sword": TAG_SWORD, "saber": TAG_SWORD, "sabre": TAG_SWORD,
	"bow": TAG_BOW,
	"palm": TAG_PALM, "palm_strike": TAG_PALM,
	"talisman": TAG_TALISMAN,
	"formation": TAG_FORMATION, "array": TAG_FORMATION,
	"pill": TAG_PILL,
	"quick": TAG_QUICK,
	"slow": TAG_SLOW,
	"buff": TAG_BUFF,
	"debuff": TAG_DEBUFF,
	"over_time": TAG_OVER_TIME,
	"burn": TAG_BURN,
	"poison": TAG_POISON,
	"curse": TAG_CURSE,
	"companion": TAG_COMPANION, "summon": TAG_COMPANION, "creature": TAG_COMPANION,
	"soul": TAG_SOUL,
	"ward": TAG_WARD, "guard": TAG_WARD, "shield": TAG_WARD,
	"heal": TAG_HEAL,
	"song": TAG_SONG,
}

const ELEMENT_TAG_MASK: int = (
	TAG_METAL | TAG_WOOD | TAG_WATER | TAG_FIRE | TAG_EARTH
	| TAG_ICE | TAG_THUNDER | TAG_WIND | TAG_LIGHT | TAG_DARK | TAG_CHAOS
)

const _DEFENSIVE_SCOPED_STATS := {
	"resist_pct": true,
	"status_resist_pct": true,
	"damage_taken_pct": true,
	"evade_pct": true,
	"block_rating": true,
	"block_pct": true,
	"ward_resist_pct": true,
	"healing_taken_pct": true,
	"soul_res_pct": true,
	"timer_resist_pct": true,
}

const _WARD_BONUS_STATS := {
	"ward_bill_pct": true,
	"cast_ward_duration": true,
	"cast_ward_duration_pct": true,
	"ward_strength_pct": true,
	"ward_drain_pct": true,
}

const _OUT_OF_FIGHT_STATS := {
	"cultivation_speed_pct": true,
	"lifespan_pct": true,
	"breakthrough_chance": true,
	"dan_doc_decay": true,
	"dan_doc_resist_pct": true,
	"tam_ma_resist_pct": true,
	"qi_deviation_pct": true,
	"alchemy_success": true,
	"refining_success": true,
	"herb_growth_pct": true,
	"mission_income_pct": true,
	"co_duyen_pct": true,
	"travel_speed_pct": true,
	"field_plots": true,
	"alchemy_yield": true,
	"density_bonus": true,
}

const _KS_NEVER_GREEDY_SET := {
	"Boundless Sea": true,
	"Ever-Burning Furnace": true,
	"Autumn Harvest": true,
	"Burning Lifespan": true,
	"Iron Covenant": true,
	"Never Drawn Blood": true,
	"Utmost Yang": true,
	"Utmost Yin": true,
	"Immovable Mountain": true,
	"Steeped to Saturation": true,
	"Ledger of Coin and Debt": true,
	"Unstruck Bronze, Unending Ring": true,
	"Bare Rack": true,
	"Sun That Never Sets": true,
	"Spirit Garden": true,
	"Spiritual Aid of the Hundred Birds": true,
	"Fire Lotus": true,
	"Mountain's Weight": true,
	"Earthen Armour": true,
	"Hundred Refinements": true,
	"Returning Wave": true,
	"Ebb Tide": true,
	"Overheat": true,
	"Flowing Water": true,
	"Sun and Rain": true,
	"Ten Thousand Poisons": true,
	"Called Blow": true,
	"Unyielding Breath": true,
	"Petrified Heartwood": true,
	"Mithridatic Vessel": true,
	"Untaught Root Surge": true,
	"Gravity of the Mountain": true,
	"Ten Thousand Swords Return": true,
	"Glass Meridians": true,
	"Hidden Moon": true,
	"Keen Edge": true,
	"Layered Earth": true,
	"No Ward": true,
	"Open Sky": true,
	"Still Water": true,
	"Blood-Debt Petrification": true,
	"Earth Vein Tap": true,
	"Thousand Talismans": true,
	"Unbroken Measure": true,
	"Keeper of the Shard": true,
	"Alchemist's Heart": true,
	"One Sword Only": true,
	"Endless Road, Steady Pace": true,
}

static var _mutex: Mutex = Mutex.new()
static var _core: RefCounted = null
static var _graph_cache: Dictionary = {}
static var _config_cache: Dictionary = {}
static var _node_class_cache: Dictionary = {}
static var force_gdscript: bool = false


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
	_node_class_cache.clear()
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
		if (
			is_instance_id_valid(tid)
			and is_same(instance_from_id(tid), tree)
			and int(ed.get("node_count", -1)) == n_nodes
			and int(ed.get("start_count", -1)) == n_starts
			and str(ed.get("baseline", "")) == base
			and (small_edges < 0 or int(ed.get("edge_count", -1)) == small_edges)
		):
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
		"handle": handle, "node_count": n_nodes, "start_count": n_starts, "baseline": base, "edge_count": edge_count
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
	var reg: DataRegistry = gd.registry
	var cl: Variant = gd.file("combat_library") if (reg != null and reg.has_file("combat_library")) else null
	var ceng: Variant = gd.file("combat_engine") if (reg != null and reg.has_file("combat_engine")) else null
	var inamed: Variant = gd.file("items_named") if (reg != null and reg.has_file("items_named")) else null
	var isets: Variant = gd.file("items_sets") if (reg != null and reg.has_file("items_sets")) else null
	_mutex.lock()
	var existing: Variant = _config_cache.get(gid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if (
			is_instance_id_valid(gid)
			and is_same(instance_from_id(gid), gd)
			and is_same(ed.get("wg", null), wg)
			and is_same(ed.get("dt", null), dt)
			and is_same(ed.get("ce", null), ce)
			and is_same(ed.get("ca", null), ca)
			and is_same(ed.get("dc", null), dc)
			and is_same(ed.get("fx", null), fx)
			and is_same(ed.get("cl", null), cl)
			and is_same(ed.get("ceng", null), ceng)
			and is_same(ed.get("inamed", null), inamed)
			and is_same(ed.get("isets", null), isets)
		):
			var hit: RefCounted = ed.get("handle") as RefCounted
			_mutex.unlock()
			return hit
	_mutex.unlock()
	var desc: Dictionary = _build_config_desc(wg, dt, ce, ca, dc, fx, cl, ceng, inamed, isets)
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
		"cl": cl,
		"ceng": ceng,
		"inamed": inamed,
		"isets": isets,
	}
	_mutex.unlock()
	return handle


## Executes the native Đạo Đồ greedy frontier allocator for [param c] and applies all mutations in place.
static func allocate(
	gd: GameData,
	tree: DaoDoTree,
	c: Character,
	rng: RandomNumberGenerator,
	focus: Array,
	stats: Dictionary = {},
	budget_ms_override: float = NAN,
	profile: PackedInt64Array = PackedInt64Array()
) -> bool:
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
	var res_v: Variant = core.call(
		&"allocate",
		ngraph,
		ncfg,
		initial_open,
		c.tree_points,
		c.realm_index,
		initial_caps,
		c.linh_can.elements,
		c.linh_can.variants,
		c.linh_can.road,
		focus_arr,
		rng,
		budget_ms_override,
		profile
	)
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
static func allocate_record(
	rec: Dictionary,
	gd: GameData,
	rng: RandomNumberGenerator,
	focus: Array,
	stats: Dictionary = {},
	tree_override: DaoDoTree = null,
	budget_ms_override: float = NAN,
	profile: PackedInt64Array = PackedInt64Array()
) -> bool:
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
	return allocate_record_packed(core, ngraph, ncfg, rec, gd, rng, focus_arr, stats, budget_ms_override, profile)


## Fast pre-packed entry point for [BuildGenerator.on_stage_up] when `core`, `ngraph`, `ncfg`, and `focus_arr`
static func allocate_record_packed(
	core: RefCounted,
	ngraph: RefCounted,
	ncfg: RefCounted,
	rec: Dictionary,
	gd: GameData,
	rng: RandomNumberGenerator,
	focus_arr: PackedStringArray,
	stats: Dictionary = {},
	budget_ms_override: float = NAN,
	profile: PackedInt64Array = PackedInt64Array()
) -> bool:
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
	var res_v: Variant = core.call(
		&"allocate",
		ngraph,
		ncfg,
		initial_open,
		tree_points,
		realm_index,
		initial_caps,
		lc_elements,
		lc_variants,
		lc_road,
		focus_arr,
		rng,
		budget_ms_override,
		profile
	)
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
			var tmp_lc := LinhCan.new()
			tmp_lc.elements = lc_elements
			tmp_lc.variants = lc_variants
			tmp_lc.road = lc_road
			tmp_lc.recompute_derived(gd)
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


## Executes native C++17 [code]DaoDoAllocator.allocate_stage_ups_batch[/code] over [param recs] in one GDExtension
## crossing using cached packed graph/config handles. Returns [code]{}[/code] when disabled, unavailable, or invalid.
static func allocate_stage_ups_batch(
	gd: GameData,
	tree: DaoDoTree,
	recs: Array,
	tree_points: PackedInt32Array,
	focuses: Array,
	profiles: Array,
	grow_seed: String,
	budget_ms_override: float = 0.0,
	items_tbl: Dictionary = {},
	allow_synergy_ks: bool = true
) -> Dictionary:
	if force_gdscript or gd == null or tree == null or recs.is_empty() or tree_points.size() != recs.size():
		return {}
	if not is_available():
		return {}
	var core: RefCounted = get_allocator()
	if core == null or not core.has_method(&"allocate_stage_ups_batch"):
		return {}
	var ngraph: RefCounted = pack_graph_cached(tree)
	if ngraph == null:
		return {}
	var ncfg: RefCounted = pack_config_cached(gd)
	if ncfg == null:
		return {}
	return allocate_stage_ups_batch_packed(
		core, ngraph, ncfg, recs, tree_points, focuses, profiles, grow_seed, budget_ms_override, items_tbl, allow_synergy_ks
	)


## Pre-packed entry point for [method allocate_stage_ups_batch] reusing cached [param core], [param ngraph], and [param ncfg].
static func allocate_stage_ups_batch_packed(
	core: RefCounted,
	ngraph: RefCounted,
	ncfg: RefCounted,
	recs: Array,
	tree_points: PackedInt32Array,
	focuses: Array,
	profiles: Array,
	grow_seed: String,
	budget_ms_override: float = 0.0,
	items_tbl: Dictionary = {},
	allow_synergy_ks: bool = true
) -> Dictionary:
	var n: int = recs.size()
	if (
		force_gdscript
		or core == null
		or ngraph == null
		or ncfg == null
		or n == 0
		or tree_points.size() != n
		or not core.has_method(&"allocate_stage_ups_batch")
	):
		return {}
	var res_v: Variant = core.call(
		&"allocate_stage_ups_batch",
		ngraph,
		ncfg,
		recs,
		tree_points,
		focuses,
		profiles,
		grow_seed,
		budget_ms_override,
		items_tbl,
		allow_synergy_ks
	)
	if not (res_v is Dictionary):
		return {}
	var res: Dictionary = res_v as Dictionary
	if res.is_empty():
		return {}
	var ok_v: Variant = res.get("ok", null)
	var oo_v: Variant = res.get("opened_offsets", null)
	var on_v: Variant = res.get("opened_nodes", null)
	var co_v: Variant = res.get("caps_offsets", null)
	var nc_v: Variant = res.get("new_caps", null)
	var ri_v: Variant = res.get("road_npc_indices", null)
	var rg_v: Variant = res.get("road_grants", null)
	var rf_v: Variant = res.get("road_finals", null)
	var be_v: Variant = res.get("budget_exceeded", null)
	var pu_v: Variant = res.get("pushes", null)
	var po_v: Variant = res.get("pops", null)
	if (
		not (ok_v is PackedByteArray)
		or not (oo_v is PackedInt32Array)
		or not (on_v is PackedInt32Array)
		or not (co_v is PackedInt32Array)
		or not (nc_v is PackedInt32Array)
		or not (ri_v is PackedInt32Array)
		or not (rg_v is Array)
		or not (rf_v is Array)
		or not (be_v is PackedByteArray)
		or not (pu_v is PackedInt32Array)
		or not (po_v is PackedInt32Array)
	):
		return {}
	var road_n: int = (ri_v as PackedInt32Array).size()
	if (
		(ok_v as PackedByteArray).size() != n
		or (oo_v as PackedInt32Array).size() != n + 1
		or (co_v as PackedInt32Array).size() != n + 1
		or (be_v as PackedByteArray).size() != n
		or (pu_v as PackedInt32Array).size() != n
		or (po_v as PackedInt32Array).size() != n
		or (rf_v as Array).size() != road_n
		or (rg_v as Array).size() != road_n
	):
		return {}
	return res


## Applies one CSR result slice from [method allocate_stage_ups_batch_packed] back onto person record [param rec],
## mirroring [method allocate_record_packed] mutation-for-mutation.
static func apply_stage_up_batch_slice(
	rec: Dictionary,
	gd: GameData,
	new_tp: int,
	bi: int,
	opened_offsets: PackedInt32Array,
	opened_nodes: PackedInt32Array,
	caps_offsets: PackedInt32Array,
	new_caps: PackedInt32Array,
	road_final: Dictionary
) -> void:
	var tn_v: Variant = rec.get("tree_nodes", null)
	var tn_arr: Array = tn_v as Array if tn_v is Array else []
	if not (tn_v is Array):
		rec["tree_nodes"] = tn_arr
	var ob: int = opened_offsets[bi]
	var oe: int = opened_offsets[bi + 1]
	for oi in range(ob, oe):
		tn_arr.append(opened_nodes[oi])
	rec["tree_points"] = new_tp - (oe - ob)
	if not road_final.is_empty():
		var lc_v: Variant = rec.get("linh_can", null)
		var lc: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
		var lc_elements: Dictionary
		var lc_variants: Dictionary
		var lc_road: Dictionary
		if not (lc_v is Dictionary):
			lc = {"elements": {}, "variants": {}, "road": {}, "rolled": [], "declined": []}
			rec["linh_can"] = lc
			lc_elements = lc["elements"] as Dictionary
			lc_variants = lc["variants"] as Dictionary
			lc_road = lc["road"] as Dictionary
		else:
			var els_v: Variant = lc.get("elements", null)
			lc_elements = els_v as Dictionary if els_v is Dictionary else {}
			var vars_v: Variant = lc.get("variants", null)
			lc_variants = vars_v as Dictionary if vars_v is Dictionary else {}
			var road_v: Variant = lc.get("road", null)
			if road_v is Dictionary:
				lc_road = road_v as Dictionary
			else:
				lc_road = {}
				lc["road"] = lc_road
		for k in road_final:
			lc_road[k] = float(road_final[k])
		if not lc_variants.is_empty():
			var tmp_lc := LinhCan.new()
			tmp_lc.elements = lc_elements
			tmp_lc.variants = lc_variants
			tmp_lc.road = lc_road
			tmp_lc.recompute_derived(gd)
	var cb: int = caps_offsets[bi]
	var ce: int = caps_offsets[bi + 1]
	if ce > cb:
		var cap_v: Variant = rec.get("capabilities", null)
		var cap_arr: Array = cap_v as Array if cap_v is Array else []
		if not (cap_v is Array):
			rec["capabilities"] = cap_arr
		for ci in range(cb, ce):
			var cap_id: int = new_caps[ci]
			if not cap_arr.has(cap_id):
				cap_arr.append(cap_id)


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


## Returns cached pre-classified node metadata for [param tree], shared identically between the native C++
## graph packer and the GDScript reference allocator in [BuildGenerator.allocate].
static func classify_tree_cached(tree: DaoDoTree) -> Dictionary:
	if tree == null:
		return {}
	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var n_starts: int = tree.starts.size()
	var base: String = tree.baseline
	_mutex.lock()
	var existing: Variant = _node_class_cache.get(tid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if (
			is_instance_id_valid(tid)
			and is_same(instance_from_id(tid), tree)
			and int(ed.get("node_count", -1)) == n_nodes
			and int(ed.get("start_count", -1)) == n_starts
			and str(ed.get("baseline", "")) == base
		):
			var hit: Dictionary = ed["data"] as Dictionary
			_mutex.unlock()
			return hit
	_mutex.unlock()
	var built: Dictionary = _classify_tree_nodes(tree)
	_mutex.lock()
	if _node_class_cache.size() >= _MAX_CACHE_ENTRIES:
		_prune_dead_ids(_node_class_cache)
	_node_class_cache[tid] = {"node_count": n_nodes, "start_count": n_starts, "baseline": base, "data": built}
	_mutex.unlock()
	return built


static func _classify_tree_nodes(tree: DaoDoTree) -> Dictionary:
	var n: int = tree.nodes.size()
	var id_to_idx: Dictionary = {}
	var node_mech_req := PackedByteArray()
	node_mech_req.resize(n)
	var node_stat_flags := PackedByteArray()
	node_stat_flags.resize(n)
	var smod_offsets := PackedInt32Array()
	smod_offsets.resize(n + 1)
	var smod_req_masks := PackedInt32Array()
	var smod_is_atk := PackedByteArray()
	var ks_flags := PackedByteArray()
	ks_flags.resize(n)
	var ks_forbid_prof := PackedInt64Array()
	ks_forbid_prof.resize(n)
	var ks_req_prof := PackedInt64Array()
	ks_req_prof.resize(n)
	var ks_forbid_el := PackedInt32Array()
	ks_forbid_el.resize(n)
	var ks_req_el := PackedInt32Array()
	ks_req_el.resize(n)
	var ks_req_tag := PackedInt32Array()
	ks_req_tag.resize(n)

	var idx: int = 0
	for raw_id_v in tree.nodes:
		var nid: int = int(raw_id_v)
		id_to_idx[nid] = idx
		var nd: Dictionary = tree.nodes[raw_id_v]
		var kind_s: String = str(nd.get("kind", ""))
		var mech: int = 0
		var sflags: int = 0
		smod_offsets[idx] = smod_req_masks.size()
		var mods_v: Variant = nd.get("mods", null)
		var mod_cnt: int = 0
		if mods_v is Array:
			for m_v in mods_v as Array:
				if not (m_v is Dictionary):
					continue
				var m: Dictionary = m_v as Dictionary
				var st: String = str(m.get("stat", ""))
				if st == "":
					continue
				mod_cnt += 1
				var mval: float = float(m.get("value", 0.0))
				var sc_v: Variant = m.get("scope", null)
				var sc: Array = sc_v as Array if sc_v is Array else []
				# Closed-stat flags (LINT-B02 notable/small guard).
				if mval > 0.0:
					if st == "block_rating" or st == "block_pct":
						sflags |= NSTAT_BLOCK
					elif st == "evade_pct":
						sflags |= NSTAT_EVADE
					elif st == "crit_chance_pct" or st == "crit_damage_pct":
						sflags |= NSTAT_CRIT
					elif _WARD_BONUS_STATS.has(st) or st == "ward_efficiency_pct" or st == "ward_resist_pct":
						sflags |= NSTAT_WARD
					elif st == "healing_pct" or st == "healing_taken_pct":
						sflags |= NSTAT_HEAL
					elif st == "art_speed_pct":
						sflags |= NSTAT_ART_SPEED
				# Mechanic requirements matching LINT-B08, LINT-B14, LINT-B19.
				if st.begins_with("companion_"):
					mech |= MECH_COMPANION
				elif st == "healing_pct":
					mech |= MECH_HEAL
				elif st == "curse_effect_pct":
					mech |= MECH_CURSE
				elif st == "status_duration_pct":
					mech |= MECH_STATUS
				elif _WARD_BONUS_STATS.has(st):
					mech |= MECH_WARD
				elif st == "reserve_eff_pct":
					mech |= MECH_RESERVE
				for raw_t in sc:
					var tl: String = str(raw_t).strip_edges().to_lower()
					if tl == "companion" or tl == "summon" or tl == "creature":
						mech |= MECH_COMPANION
					elif tl == "curse":
						mech |= MECH_CURSE
				# Offensive scoped mods matching LINT-B10 & LINT-B23.
				if not sc.is_empty() and not _DEFENSIVE_SCOPED_STATS.has(st) and not _OUT_OF_FIGHT_STATS.has(st):
					var req_mask: int = 0
					if st == "convert_pct":
						for raw_t in sc:
							var parts: PackedStringArray = str(raw_t).strip_edges().to_lower().split(">")
							if parts.size() >= 1:
								req_mask |= int(TAG_BITS.get(parts[0], 0))
					elif st == "stack_effect_pct" or st == "stack_duration_pct":
						var has_deb: bool = false
						var has_hoa: bool = false
						var has_moc: bool = false
						for raw_t in sc:
							var tl: String = str(raw_t).strip_edges().to_lower()
							if tl == "debuff":
								has_deb = true
							elif tl == "hoa" or tl == "fire":
								has_hoa = true
							elif tl == "moc" or tl == "wood":
								has_moc = true
							req_mask |= int(TAG_BITS.get(tl, 0))
						if has_deb and has_hoa:
							req_mask = TAG_BURN
						elif has_deb and has_moc:
							req_mask = TAG_POISON
					else:
						for raw_t in sc:
							var tl: String = str(raw_t).strip_edges().to_lower()
							req_mask |= int(TAG_BITS.get(tl, 0))
					if req_mask != 0:
						smod_req_masks.append(req_mask)
						smod_is_atk.append(1 if (st == "attack_pct" and mval > 0.0) else 0)
		if kind_s == "notable" and mod_cnt == 0 and str(nd.get("effect", "")) == "":
			var ncap: int = int(nd.get("cap", 0)) if nd.has("cap") else 0
			if ncap == 0 or ncap == 5 or ncap == 22:
				sflags |= NSTAT_EMPTY_NOTABLE
		node_mech_req[idx] = mech
		node_stat_flags[idx] = sflags

		# Strict synergistic Keystone rules (LINT-B01/B02/B03 verified; all others in _KS_NEVER_GREEDY_SET).
		if kind_s == "keystone":
			var ef_short: String = str(nd.get("effect", nd.get("name", ""))).split(" (")[0].strip_edges()
			var kf: int = 0
			var kfp: int = 0
			var krp: int = 0
			var kfe: int = 0
			var kre: int = 0
			var krt: int = 0
			if _KS_NEVER_GREEDY_SET.has(ef_short):
				kf |= KS_NEVER_GREEDY
			match ef_short:
				"Nirvana":
					kfp |= PROF_HAS_HEAL | PROF_CLOSED_HEAL
				"Heaven's Eye":
					krp |= PROF_KS_HAS_EXPOSED
					kfp |= PROF_HAS_WARD | PROF_CLOSED_CRIT
				"Fire Feeds Fire":
					krp |= PROF_KS_HAS_BURN
					kre |= TAG_FIRE
					kfe |= TAG_WATER
				"Frost Seal":
					krp |= PROF_KS_HAS_ICE
					kfe |= TAG_FIRE
				"Ageless Pine":
					krp |= PROF_KS_HAS_WOOD_BUFF
				"Strangling Vines":
					krp |= PROF_KS_HAS_WOOD_DEBUFF
				"Water Begets Wood":
					kre |= TAG_WATER | TAG_WOOD
					krp |= PROF_KS_HAS_WATER_BUFF
					kfe |= TAG_EARTH
				"Wood Begets Fire":
					kre |= TAG_WOOD | TAG_FIRE
					krp |= PROF_KS_HAS_WOOD_BUFF
					kfe |= TAG_METAL
				"Metal Begets Water":
					kre |= TAG_METAL | TAG_WATER
					kfe |= TAG_WOOD
				"Rising Tide":
					kre |= TAG_WATER
					krp |= PROF_KS_HAS_WATER_STACK
				_:
					kf |= KS_NEVER_GREEDY
			ks_flags[idx] = kf
			ks_forbid_prof[idx] = kfp
			ks_req_prof[idx] = krp
			ks_forbid_el[idx] = kfe
			ks_req_el[idx] = kre
			ks_req_tag[idx] = krt
		idx += 1
	smod_offsets[n] = smod_req_masks.size()
	return {
		"id_to_idx": id_to_idx,
		"node_mech_req": node_mech_req,
		"node_stat_flags": node_stat_flags,
		"smod_offsets": smod_offsets,
		"smod_req_masks": smod_req_masks,
		"smod_is_atk": smod_is_atk,
		"ks_flags": ks_flags,
		"ks_forbid_prof": ks_forbid_prof,
		"ks_req_prof": ks_req_prof,
		"ks_forbid_el": ks_forbid_el,
		"ks_req_el": ks_req_el,
		"ks_req_tag": ks_req_tag,
	}


static func _build_graph_desc(tree: DaoDoTree) -> Dictionary:
	var cls: Dictionary = classify_tree_cached(tree)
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
	var node_block_inv := PackedFloat64Array()
	node_block_inv.resize(n)
	var node_evade_inv := PackedFloat64Array()
	node_evade_inv.resize(n)
	var node_stack_tags := PackedInt32Array()
	node_stack_tags.resize(n)
	var node_conv_offsets := PackedInt32Array()
	node_conv_offsets.resize(n + 1)
	var node_conv_targets := PackedStringArray()
	var node_conv_values := PackedFloat64Array()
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
		node_conv_offsets[idx] = node_conv_targets.size()
		var mods_v: Variant = nd.get("mods", null)
		if mods_v is Array:
			var block_v: float = 0.0
			var evade_v: float = 0.0
			var st_tags: int = 0
			for m_v in mods_v as Array:
				if not (m_v is Dictionary):
					continue
				var md: Dictionary = m_v as Dictionary
				var st_k: String = str(md.get("stat", ""))
				if st_k == "block_rating" or st_k == "block_pct":
					var sc_v: Variant = md.get("scope", null)
					if not (sc_v is Array) or (sc_v as Array).is_empty():
						block_v += float(md.get("value", 0.0))
				elif st_k == "evade_pct":
					var sc_v2: Variant = md.get("scope", null)
					if not (sc_v2 is Array) or (sc_v2 as Array).is_empty():
						evade_v += float(md.get("value", 0.0))
				elif st_k == "convert_pct":
					var sc_v3: Variant = md.get("scope", null)
					if sc_v3 is Array:
						var cval: float = float(md.get("value", 0.0))
						for raw_s in sc_v3 as Array:
							var ss: String = str(raw_s).strip_edges().to_lower()
							if ss.begins_with("physical>"):
								node_conv_targets.append(ss.substr(9))
								node_conv_values.append(cval)
				elif st_k == "stack_grant":
					var sc_v4: Variant = md.get("scope", null)
					if sc_v4 is Array:
						for raw_s in sc_v4 as Array:
							var tl: String = str(raw_s).strip_edges().to_lower()
							st_tags |= int(TAG_BITS.get(tl, 0))
			node_block_inv[idx] = block_v
			node_evade_inv[idx] = evade_v
			node_stack_tags[idx] = st_tags
		idx += 1
	area_id_offsets[n] = area_id_strs.size()
	adj_offsets[n] = adj_raw_dsts.size()
	grant_offsets[n] = grant_keys.size()
	node_conv_offsets[n] = node_conv_targets.size()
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
		"node_mech_req": cls["node_mech_req"],
		"node_stat_flags": cls["node_stat_flags"],
		"smod_offsets": cls["smod_offsets"],
		"smod_req_masks": cls["smod_req_masks"],
		"smod_is_atk": cls["smod_is_atk"],
		"ks_flags": cls["ks_flags"],
		"ks_forbid_prof": cls["ks_forbid_prof"],
		"ks_req_prof": cls["ks_req_prof"],
		"ks_forbid_el": cls["ks_forbid_el"],
		"ks_req_el": cls["ks_req_el"],
		"ks_req_tag": cls["ks_req_tag"],
		"node_block_inv": node_block_inv,
		"node_evade_inv": node_evade_inv,
		"node_stack_tags": node_stack_tags,
		"node_conv_offsets": node_conv_offsets,
		"node_conv_targets": node_conv_targets,
		"node_conv_values": node_conv_values,
		"start_of": tree.start_of,
	}


static func _build_config_desc(
	wg: Dictionary,
	dt: Dictionary,
	ce: Dictionary,
	ca: Dictionary,
	dc: Dictionary,
	fx: Dictionary,
	cl: Variant = null,
	ceng: Variant = null,
	inamed: Variant = null,
	isets: Variant = null
) -> Dictionary:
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
			variants.append(
				{"id": str(vd.get("id", "")), "is_innate": str(vd.get("origin", "")) == "innate", "requires": req}
			)
	var vp_v: Variant = lc_cfg.get("variant_parents")
	var variant_parents: Dictionary = vp_v as Dictionary if vp_v is Dictionary else {}
	var caps_v: Variant = dc.get("capabilities")
	var caps: Array = caps_v as Array if caps_v is Array else []
	var effs_v: Variant = fx.get("effects")
	var effs: Dictionary = effs_v as Dictionary if effs_v is Dictionary else {}
	var desc: Dictionary = {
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
	if cl is Dictionary:
		desc["combat_library"] = cl
	if ceng is Dictionary:
		desc["combat_engine"] = ceng
	if inamed is Dictionary:
		desc["items_named"] = inamed
	if isets is Dictionary:
		desc["items_sets"] = isets
	var arch_arr_v: Variant = wg.get("archetypes")
	if arch_arr_v is Array:
		var arch_focus: Dictionary = {}
		for a_v in arch_arr_v as Array:
			if not (a_v is Dictionary):
				continue
			var ad: Dictionary = a_v as Dictionary
			var aid: String = str(ad.get("id", ""))
			if aid == "" or arch_focus.has(aid):
				continue
			var tf_v: Variant = ad.get("tree_focus")
			var tf := PackedStringArray()
			if tf_v is Array:
				for f in tf_v as Array:
					if f is String or f is StringName:
						var fs: String = String(f)
						if fs != "" and not tf.has(fs):
							tf.append(fs)
			arch_focus[aid] = tf
		desc["archetype_focus"] = arch_focus
	return desc
