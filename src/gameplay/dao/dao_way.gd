class_name DaoWay
extends RefCounted
## Pure-RefCounted loader, weak-cached O(1) graph index, BFS query API, and parity validator

## DataRegistry file key for The Way catalog (`assets/data/dao.json`).
const DATA_FILE := "dao"
## Modifier System base grade budgets in W (`modifiers.md` Formulas C).
const GRADE_SMALL := 1.2
const GRADE_NOTABLE := 8.0
## Đạo Đồ v5 mean W/pt target (`dao-do.md` Formulas A2) and Dao floor factor (`dao.md` Formulas D1).
const W_BAR_TARGET := 2.58
const MEAN_FLOOR_FACTOR := 0.72
## Authoring geometry guards (`dao.md` Formulas D1 part 1).
const MIN_SPACING := 0.6
const GRAZE_THRESHOLD := 0.25
## R15b Fifth Dao (`dao.md` Rule 9, `76-phan-than.md`): Phân Thân capstone *The Avatar Walks*
const BASE_MAX_WAYS: int = 4
const AVATAR_MAX_WAYS: int = 5
const AVATAR_WAY_ID: String = "phan_than"
const AVATAR_CAPSTONE_EFFECT: String = "The Avatar Walks"
const AVATAR_GLIMPSE_KEY: String = "avatar"
const AVATAR_STAT_SCALE: float = 0.5
## R30 Two Guards (`ky_go` capstone *Every Move Was Planned*).
const TWO_GUARDS_EFFECT: String = "Every Move Was Planned"
## Bonus glimpse offer notable (*Innate Understanding* in `hon_don`).
const INNATE_UNDERSTANDING_EFFECT: String = "Innate Understanding"
## Effects handled directly in GDScript (exempt from blank-mods dead-node checks).
const GDSCRIPT_HANDLED_EFFECTS := {
	AVATAR_CAPSTONE_EFFECT: true,
	TWO_GUARDS_EFFECT: true,
	INNATE_UNDERSTANDING_EFFECT: true,
}
## Curated sect signature Ways for the 1-slot Sect Signature glimpse draw (`MP-16`).
const SECT_SIGNATURE_WAYS := {
	"thien_xu": ["tran_array", "tinh_tu", "kiem", "bat_quai", "thien_co"],
	"tung_dao": ["moc", "dan", "an_tinh", "tieu_dao", "thu"],
	"lac_ha": ["kiem", "hoa", "quang", "nhat_duong", "thien_dao"],
	"thinh_vu": ["thuy", "phong", "kiem", "am", "am_khi"],
	"bang_tam": ["bang", "thuy", "kiem", "tam", "chan_nga"],
	"thuy_vi": ["moc", "dan", "doc", "thu", "duong_sinh"],
	"phuong_minh": ["hoa", "phung_hoa", "quang", "dan", "nhat_duong"],
	"hong_lo": ["ky_craft", "hoa", "kim", "dan"],
	"da_quang": ["am", "quang", "am_khi", "kiem"],
	"thien_bao": ["ky_craft", "can_khon", "dan", "tran_array"],
	"thai_chi": ["moc", "dan", "doc", "an_tinh"],
	"van_hac": ["tho", "thuan_bash", "kiem", "chan_nga"],
	"cung_tinh": ["tinh_tu", "menh", "bat_quai", "thien_co"],
	"phat_y": ["quang", "bo_de", "tam", "an_tinh"],
	"cuu_cao": ["phong", "kiem", "tieu_dao", "thien_co"],
	"ham_nguyet": ["thuy", "am", "bang", "tam"],
	"lang_dao": ["thuy", "kiem", "tieu_dao", "thuong"],
}
## Element/tag -> matching Dao Way IDs & categories for the 2-slot Build-Affinity glimpse draw (`MP-16`).
const _AFFINITY_TAG_WAYS := {
	"kim": ["kim", "kiem", "ky_craft", "am_khi", "thuong"],
	"metal": ["kim", "kiem", "ky_craft", "am_khi", "thuong"],
	"moc": ["moc", "dan", "doc", "duong_sinh", "thu"],
	"wood": ["moc", "dan", "doc", "duong_sinh", "thu"],
	"thuy": ["thuy", "bang", "bich_thuy", "tam", "an_tinh"],
	"water": ["thuy", "bang", "bich_thuy", "tam", "an_tinh"],
	"hoa": ["hoa", "phung_hoa", "dan", "nhat_duong", "ky_craft"],
	"fire": ["hoa", "phung_hoa", "dan", "nhat_duong", "ky_craft"],
	"tho": ["tho", "thuan_bash", "chan_quake", "kien_abode", "an_dat"],
	"earth": ["tho", "thuan_bash", "chan_quake", "kien_abode", "an_dat"],
	"bang": ["bang", "thuy", "tam", "chan_nga"],
	"ice": ["bang", "thuy", "tam", "chan_nga"],
	"cold": ["bang", "thuy", "tam", "chan_nga"],
	"loi": ["loi", "van_kiep", "kiep", "thien_dao"],
	"thunder": ["loi", "van_kiep", "kiep", "thien_dao"],
	"lightning": ["loi", "van_kiep", "kiep", "thien_dao"],
	"phong": ["phong", "tieu_dao", "bien_huyen", "kiem"],
	"wind": ["phong", "tieu_dao", "bien_huyen", "kiem"],
	"hon_don": ["hon_don", "nghich", "can_khon", "luan_hoi"],
	"chaos": ["hon_don", "nghich", "can_khon", "luan_hoi"],
	"am": ["am", "am_tinh", "am_khi", "ma"],
	"quang": ["quang", "nhat_duong", "bo_de", "thien_dao"],
	"light": ["quang", "nhat_duong", "bo_de", "thien_dao"],
	"sword": ["kiem", "kim", "nhat_khi"],
	"spear": ["thuong", "con", "dai_dung"],
	"staff": ["con", "thuong", "thuan_bash"],
	"fist": ["dai_dung", "chan_nga", "tho"],
	"palm": ["tam", "chan_nga", "bich_thuy"],
	"ward": ["thuan_bash", "bao_ho", "tran_array", "tho"],
	"heal": ["dan", "duong_sinh", "moc", "bo_de"],
	"poison": ["doc", "moc", "am_khi"],
	"curse": ["am", "doc", "ma", "cam_che"],
	"soul": ["hon_phach", "bo_de", "tam", "bi_ai"],
	"companion": ["thu", "bach_ho", "bao_ho", "phan_than"],
	"song": ["cam", "ba_hi", "tam"],
}
## Default dynamic affinity score boost applied when a caller supplies an optional
## `focus_category` / Sect-Stele attunement hook (`Council P1-5`, `Codex GP10`).
const DEFAULT_FOCUS_CATEGORY_WEIGHT: float = 4.0
## Top-band size cap for Slot-1 dynamic 301-Way affinity keyed selection.
const _DYNAMIC_AFFINITY_TOP_BAND: int = 12
## Weapon/gear base ID -> [scope_tag, category] signals for dynamic 301-Way affinity.
## Every scope_tag MUST exist as a real modifier scope in `assets/data/dao.json`.
const _ITEM_BASE_SIGNALS := {
	"phi_kiem": ["sword", "arms"],
	"thuong": ["pierce", "arms"],
	"mao": ["pierce", "arms"],
	"con": ["weapon", "arms"],
	"phu": ["weapon", "arms"],
	"cung": ["bow", "arms"],
	"bua_ren": ["weapon", "craft"],
	"cham": ["pierce", "arts"],
	"tien_tieu": ["pierce", "arms"],
	"keo_cat": ["bleed", "arms"],
	"sao_do": ["force", "arts"],
	"cam": ["force", "arts"],
	"phien": ["fan", "arts"],
	"quat_so": ["fan", "arts"],
	"an": ["seal", "rules"],
	"ban_tinh": ["formation", "craft"],
	"but_long": ["seal", "craft"],
	"chuong_rong": ["soul", "soul"],
	"loi_truong": ["lightning", "element"],
	"lac_thiet": ["weapon", "arms"],
	"giap": ["physical", "defense"],
	"dao_bao": ["force", "defense"],
	"thuan": ["physical", "defense"],
	"chuong": ["force", "defense"],
	"ho_lo": ["buff", "craft"],
	"ky": ["formation", "craft"],
	"co": ["formation", "craft"],
	"kinh": ["soul", "soul"],
	"huong_lo": ["soul", "soul"],
	"dang": ["fire", "soul"],
	"nhan": ["buff", "life"],
	"ngoc_boi": ["buff", "defense"],
}
## Cluster Mastery group ID -> {cat, stats, scopes} signals for dynamic 301-Way affinity.
## Every scope MUST exist in `assets/data/dao.json`, and every stat MUST appear in `dao.json` `theme_stats`.
const _MASTERY_GROUP_SIGNALS := {
	"fire_offense": {"cat": "element", "stats": ["attack_pct", "resist_pen_pct"], "scopes": ["fire", "hoa"]},
	"water_ice": {"cat": "element", "stats": ["attack_pct", "status_duration_pct"], "scopes": ["cold", "thuy", "bang"]},
	"wood_wind": {"cat": "element", "stats": ["attack_pct", "art_speed_pct"], "scopes": ["moc", "phong"]},
	"earth_weight": {"cat": "defense", "stats": ["defense_pct", "block_rating"], "scopes": ["tho", "physical"]},
	"metal_blade": {"cat": "arms", "stats": ["artifact_attack_pct", "pierce_pct"], "scopes": ["sword", "kim", "physical"]},
	"variant_chaos": {"cat": "heaven", "stats": ["resist_pen_pct", "element_affinity_pct"], "scopes": ["lightning", "light", "chaos", "loi"]},
	"crit_precision": {"cat": "arms", "stats": ["crit_chance_pct", "crit_damage_pct", "accuracy_pct"], "scopes": []},
	"art_tempo": {"cat": "arts", "stats": ["art_speed_pct", "art_cost_pct", "basic_speed_pct"], "scopes": ["art", "basic"]},
	"penetration": {"cat": "arms", "stats": ["pierce_pct", "resist_pen_pct"], "scopes": ["pierce"]},
	"ailment_curse": {"cat": "rules", "stats": ["stack_effect_pct", "stack_duration_pct", "status_duration_pct"], "scopes": ["over_time", "poison", "curse"]},
	"vitality_regen": {"cat": "life", "stats": ["khi_huyet_pct", "health_regen_pct", "healing_pct"], "scopes": ["buff"]},
	"linh_luc_flow": {"cat": "arts", "stats": ["linh_luc_pct", "linh_luc_regen_pct", "linh_luc_regen_inc_pct"], "scopes": []},
	"guard_ward": {"cat": "defense", "stats": ["defense_pct", "block_rating", "body_shield_pct", "ward_efficiency_pct"], "scopes": ["force", "physical"]},
	"evasion_shadow": {"cat": "life", "stats": ["evade_pct", "stealth", "escape_pct", "travel_speed_pct"], "scopes": ["am", "phong"]},
	"soul_mind": {"cat": "soul", "stats": ["x_soul", "soul_res_pct", "than_thuc_pct", "tam_ma_resist_pct"], "scopes": ["soul"]},
	"companion": {"cat": "companion", "stats": ["companion_power_pct", "companion_health_pct", "taming_chance"], "scopes": ["beast", "creature"]},
	"formation_alchemy": {"cat": "craft", "stats": ["formation_power_pct", "alchemy_success", "talisman_power_pct", "pill_effect_pct"], "scopes": ["formation", "seal"]},
	"cult_breakthrough": {"cat": "heaven", "stats": ["cultivation_speed_pct", "breakthrough_chance", "lifespan_pct"], "scopes": []},
	"cult_talents": {"cat": "life", "stats": ["ngo_tinh", "can_cot", "dao_tam", "khi_van", "mi_luc"], "scopes": []},
}
## Combat art tag -> inferred Way category for live build signal scoring.
const _ART_TAG_CATEGORIES := {
	"sword": "arms",
	"spear": "arms",
	"staff": "arms",
	"axe": "arms",
	"bow": "arms",
	"fist": "arms",
	"palm": "arms",
	"blade": "arms",
	"ward": "defense",
	"shield": "defense",
	"guard": "defense",
	"soul": "soul",
	"mind": "soul",
	"companion": "companion",
	"beast": "companion",
	"swarm": "companion",
	"talisman": "craft",
	"formation": "craft",
	"alchemy": "craft",
	"heal": "life",
	"song": "arts",
	"curse": "rules",
	"poison": "element",
	"fire": "element",
	"cold": "element",
	"lightning": "element",
	"light": "element",
	"chaos": "heaven",
}
## Canonical Way category IDs across `assets/data/dao.json` (10 categories).
const VALID_CATEGORIES := {
	"arms": true,
	"arts": true,
	"companion": true,
	"craft": true,
	"defense": true,
	"element": true,
	"heaven": true,
	"life": true,
	"rules": true,
	"soul": true
}

const _MAX_CACHE: int = 64
const _CODE_KIND := {"S": "start", "R": "road", "s": "small", "N": "notable", "K": "capstone"}
const _CODE_TIER := {"M": "major", "m": "minor", "K": "keystone", "E": "enabler"}
const _VALID_KINDS := {"start": true, "road": true, "small": true, "notable": true, "capstone": true}
const _VALID_CAPSTONE_TIERS := {"keystone": true, "enabler": true}
const _VALID_NOTABLE_TIERS := {"major": true, "minor": true}
const _VALID_DAMAGE_TYPES := {
	"physical": true,
	"force": true,
	"fire": true,
	"cold": true,
	"lightning": true,
	"light": true,
	"chaos": true,
	"soul": true
}
const _RARE_STATS := {
	"bonus_slots": true,
	"free_slots": true,
	"field_plots": true,
	"alchemy_yield": true,
	"stack_grant": true,
	"bonus_ward_slots": true,
	"beast_slots": true,
	"talisman_stock": true,
	"artifact_slots": true,
}
const _FORBIDDEN_EXACT := {
	"resist_cap_pct": true,
	"crit_cap_pct": true,
	"crit_mult_cap": true,
	"c_comp_cap": true,
	"q_extras_ceiling_pp": true,
	"evade_cap": true,
	"pierce_cap": true,
	"stack_cap": true,
	"status_stack_cap": true,
	"cultivation_speed_mult": true,
	"lifespan_mult": true,
	"breakthrough_mult": true,
	"root_mult": true,
	"purity_mult": true,
}
const _REQUIRED_CONSTANTS := [
	"dao_node_cost",
	"dao_premium",
	"dao_node_count",
	"dao_node_min",
	"dao_node_max",
	"dao_keystone_min",
	"dao_keystone_max",
	"dao_capstone_depth",
	"dao_node_tol",
	"dao_rate_cap_pct",
	"dao_req_purity_min",
	"dao_shared_minor_max",
	"dao_art_share_max",
	"dao_two_art_max",
	"dao_glimpses_per_realm",
	"dao_glimpse_realm_min",
	"dao_offer_size",
	"dao_open_min",
	"npc_dao_chance",
	"npc_dao_share",
]

static var _cache_mutex: Mutex = Mutex.new()
## gd.get_instance_id() -> {src, realms_src, frozen, schema_version, baseline, constants, c_cost, c_dao, dao_premium, npc_dao_share, way_ids, way_by_id, graphs, pts_by_lv, stage_first_by_realm}
static var _cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_cat: Dictionary = {}
static var _last_frozen: bool = false
static var _fallback_prep_choices: Array = []


## Clears the internal weak catalog cache (useful for cold-load benchmarks and isolated tests).
static func clear_cache() -> void:
	_cache_mutex.lock()
	_cache.clear()
	_last_gd_id = 0
	_last_cat = {}
	_last_frozen = false
	_fallback_prep_choices = []
	_cache_mutex.unlock()


## Returns the weak-cached read-only catalog index over frozen [code]gd.file("dao")[/code].
static func catalog(gd: GameData) -> Dictionary:
	if gd == null:
		return _empty_catalog()
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cache_mutex.lock()
	if (
		gid == _last_gd_id
		and _last_frozen
		and is_frz
		and not _last_cat.is_empty()
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
	):
		var fast_cat: Dictionary = _last_cat
		_cache_mutex.unlock()
		return fast_cat
	_cache_mutex.unlock()
	var src: Dictionary = gd.file(DATA_FILE)
	if src.is_empty():
		return _empty_catalog()
	var realms_src: Dictionary = (
		gd.file("cultivation_realms") if (gd.registry != null and gd.registry.has_file("cultivation_realms")) else {}
	)
	_cache_mutex.lock()
	var existing: Variant = _cache.get(gid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("src", null), src) and is_same(ed.get("realms_src", null), realms_src):
			if is_frz and not bool(ed.get("frozen", false)):
				_refresh_catalog_scalars(ed, src)
				ed["frozen"] = true
			_last_gd_id = gid
			_last_cat = ed
			_last_frozen = is_frz
			_cache_mutex.unlock()
			return ed
	_cache_mutex.unlock()
	var built: Dictionary = _build_catalog_index(src, realms_src, is_frz)
	_cache_mutex.lock()
	if _cache.size() >= _MAX_CACHE:
		var dead_ids: Array = []
		for cid in _cache:
			if not is_instance_id_valid(int(cid)):
				dead_ids.append(cid)
		for cid in dead_ids:
			_cache.erase(cid)
		if _cache.size() >= _MAX_CACHE:
			_cache.clear()
	_cache[gid] = built
	_last_gd_id = gid
	_last_cat = built
	_last_frozen = is_frz
	_cache_mutex.unlock()
	return built


## Returns the [code]constants[/code] dictionary from [code]dao.json[/code], or an empty dictionary.
static func constants(gd: GameData) -> Dictionary:
	var cat: Dictionary = catalog(gd)
	var c: Variant = cat.get("constants", null)
	return c as Dictionary if c is Dictionary else {}


## Returns canonical ascending Way IDs from [code]dao.json[/code].
static func way_ids(gd: GameData) -> PackedStringArray:
	var cat: Dictionary = catalog(gd)
	var ids: Variant = cat.get("way_ids", null)
	return ids as PackedStringArray if ids is PackedStringArray else PackedStringArray()


## Returns the frozen Way dictionary for [param way_id], or an empty dictionary if absent.
static func way(gd: GameData, way_id: String) -> Dictionary:
	var cat: Dictionary = catalog(gd)
	var by_id: Dictionary = cat["way_by_id"] as Dictionary
	var w: Variant = by_id.get(way_id, null)
	return w as Dictionary if w is Dictionary else {}


## True iff [param category] is a valid Way category in [code]dao.json[/code] (or [constant VALID_CATEGORIES]).
static func is_valid_category(gd: GameData, category: String) -> bool:
	var cs: String = category.strip_edges()
	if cs == "":
		return false
	if gd != null:
		var cat_set_v: Variant = catalog(gd).get("categories", null)
		if cat_set_v is Dictionary and not (cat_set_v as Dictionary).is_empty():
			return (cat_set_v as Dictionary).has(cs)
	return VALID_CATEGORIES.has(cs)


## Returns the canonical array of node dictionaries for [param way_id] (unpacked and cached).
static func way_nodes(gd: GameData, way_id: String) -> Array:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return []
	return g["nodes"] as Array


## Returns the canonical array of undirected `[u, v]` edge pairs for [param way_id].
static func way_edges(gd: GameData, way_id: String) -> Array:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return []
	return g["edges"] as Array


## Unpacks a single Way dictionary (packed `nodes_pack`/`edges_pack` or already-expanded)
static func unpack_way(w: Dictionary) -> Dictionary:
	if w.has("nodes") and w.has("edges"):
		return w
	var out: Dictionary = w.duplicate(false)
	var decoded: Dictionary = _decode_packed_way(w)
	out["nodes"] = decoded["nodes"]
	out["edges"] = decoded["edges"]
	return out


## Returns the frozen node dictionary for [param node_id] inside [param way_id], or {}.
static func node(gd: GameData, way_id: String, node_id: int) -> Dictionary:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return {}
	var nodes_arr: Array = g["nodes"] as Array
	if bool(g["dense"]):
		if node_id >= 0 and node_id < nodes_arr.size():
			var nv: Variant = nodes_arr[node_id]
			return nv as Dictionary if nv is Dictionary else {}
		return {}
	var n_map: Dictionary = g["node_by_id"] as Dictionary
	var mapped: Variant = n_map.get(node_id, null)
	return mapped as Dictionary if mapped is Dictionary else {}


## Returns adjacent node IDs for [param node_id] inside [param way_id] as a [PackedInt32Array].
static func neighbors(gd: GameData, way_id: String, node_id: int) -> PackedInt32Array:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return PackedInt32Array()
	if bool(g["dense"]):
		var offsets: PackedInt32Array = g["adj_offsets"] as PackedInt32Array
		if node_id < 0 or node_id + 1 >= offsets.size():
			return PackedInt32Array()
		var start_idx: int = offsets[node_id]
		var end_idx: int = offsets[node_id + 1]
		if end_idx <= start_idx:
			return PackedInt32Array()
		var targets: PackedInt32Array = g["adj_targets"] as PackedInt32Array
		return targets.slice(start_idx, end_idx)
	var adj_map: Dictionary = g["adj_map"] as Dictionary
	var adj_v: Variant = adj_map.get(node_id, null)
	return adj_v as PackedInt32Array if adj_v is PackedInt32Array else PackedInt32Array()


## Computes a deterministic BFS shortest path from [param from_id] to [param to_id] inside [param way_id].
static func shortest_path(gd: GameData, way_id: String, from_id: int, to_id: int) -> PackedInt32Array:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return PackedInt32Array()
	var is_dense: bool = bool(g["dense"])
	var nodes_arr: Array = g["nodes"] as Array
	var n_count: int = nodes_arr.size()
	if is_dense:
		if from_id < 0 or from_id >= n_count or to_id < 0 or to_id >= n_count:
			return PackedInt32Array()
		if from_id == to_id:
			return PackedInt32Array([from_id])
		var parent := PackedInt32Array()
		parent.resize(n_count)
		parent.fill(-1)
		parent[from_id] = from_id
		var queue := PackedInt32Array()
		queue.resize(n_count)
		var q_head: int = 0
		var q_tail: int = 0
		queue[q_tail] = from_id
		q_tail += 1
		var offsets: PackedInt32Array = g["adj_offsets"] as PackedInt32Array
		var targets: PackedInt32Array = g["adj_targets"] as PackedInt32Array
		var found: bool = false
		while q_head < q_tail:
			var u: int = queue[q_head]
			q_head += 1
			var lo: int = offsets[u]
			var hi: int = offsets[u + 1]
			for idx in range(lo, hi):
				var v: int = targets[idx]
				if parent[v] == -1:
					parent[v] = u
					if v == to_id:
						found = true
						break
					queue[q_tail] = v
					q_tail += 1
			if found:
				break
		if not found:
			return PackedInt32Array()
		var rev := PackedInt32Array()
		var cur: int = to_id
		while true:
			rev.append(cur)
			if cur == from_id:
				break
			cur = parent[cur]
		rev.reverse()
		return rev
	# Sparse fallback (deprecated node IDs)
	var n_map: Dictionary = g["node_by_id"] as Dictionary
	if not n_map.has(from_id) or not n_map.has(to_id):
		return PackedInt32Array()
	if from_id == to_id:
		return PackedInt32Array([from_id])
	var adj_map: Dictionary = g["adj_map"] as Dictionary
	var par_map: Dictionary = {from_id: from_id}
	var q_arr: Array[int] = [from_id]
	var head: int = 0
	var hit: bool = false
	while head < q_arr.size():
		var u: int = q_arr[head]
		head += 1
		var nb: PackedInt32Array = adj_map.get(u, PackedInt32Array())
		for v in nb:
			if not par_map.has(v):
				par_map[v] = u
				if v == to_id:
					hit = true
					break
				q_arr.append(v)
		if hit:
			break
	if not hit:
		return PackedInt32Array()
	var path := PackedInt32Array()
	var c_id: int = to_id
	while true:
		path.append(c_id)
		if c_id == from_id:
			break
		c_id = int(par_map[c_id])
	path.reverse()
	return path


## Computes BFS shortest-path distances from [code]start_id[/code] to every capstone node in [param way_id].
static func capstone_depths(gd: GameData, way_id: String) -> Dictionary:
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return {}
	var start_id: int = int(g["start_id"])
	var nodes_arr: Array = g["nodes"] as Array
	var out: Dictionary = {}
	if bool(g["dense"]):
		var n_count: int = nodes_arr.size()
		if start_id < 0 or start_id >= n_count:
			return {}
		var dist := PackedInt32Array()
		dist.resize(n_count)
		dist.fill(-1)
		dist[start_id] = 0
		var queue := PackedInt32Array()
		queue.resize(n_count)
		var q_head: int = 0
		var q_tail: int = 0
		queue[q_tail] = start_id
		q_tail += 1
		var offsets: PackedInt32Array = g["adj_offsets"] as PackedInt32Array
		var targets: PackedInt32Array = g["adj_targets"] as PackedInt32Array
		while q_head < q_tail:
			var u: int = queue[q_head]
			q_head += 1
			var du: int = dist[u] + 1
			var lo: int = offsets[u]
			var hi: int = offsets[u + 1]
			for idx in range(lo, hi):
				var v: int = targets[idx]
				if dist[v] == -1:
					dist[v] = du
					queue[q_tail] = v
					q_tail += 1
		for i in n_count:
			var n: Dictionary = nodes_arr[i] as Dictionary
			if str(n.get("kind", "")) == "capstone":
				out[i] = dist[i]
		return out
	# Sparse fallback
	var dist_map: Dictionary = {start_id: 0}
	var q_arr: Array[int] = [start_id]
	var head: int = 0
	var adj_map: Dictionary = g["adj_map"] as Dictionary
	while head < q_arr.size():
		var u: int = q_arr[head]
		head += 1
		var du: int = int(dist_map[u]) + 1
		var nb: PackedInt32Array = adj_map.get(u, PackedInt32Array())
		for v in nb:
			if not dist_map.has(v):
				dist_map[v] = du
				q_arr.append(v)
	for nv in nodes_arr:
		if nv is Dictionary and str((nv as Dictionary).get("kind", "")) == "capstone":
			var nid: int = int((nv as Dictionary).get("id", -1))
			out[nid] = int(dist_map.get(nid, -1))
	return out


## Validates [code]dao.json[/code] (or an optional [param raw_override] Dictionary) against all
static func validate_catalog(gd: GameData, raw_override: Variant = null) -> PackedStringArray:
	var errors := PackedStringArray()
	var data_v: Variant = raw_override if raw_override != null else (gd.file(DATA_FILE) if gd != null else null)
	if not (data_v is Dictionary):
		errors.append("Top-level dao.json must be a Dictionary")
		return errors
	var data: Dictionary = data_v as Dictionary
	var known_stats: Dictionary = {}
	var has_known_stats: bool = false
	if gd != null and gd.registry != null and gd.registry.has_file("character_stat_labels"):
		var lbl_file: Dictionary = gd.file("character_stat_labels")
		var lbls: Variant = lbl_file.get("labels", null)
		if lbls is Dictionary:
			known_stats = lbls as Dictionary
			has_known_stats = not known_stats.is_empty()
	var sv: Variant = data.get("schema_version", null)
	if not DataRegistry.is_json_int(sv) or float(sv) < 1.0:
		errors.append("schema_version must be integer >= 1")
	var baseline_s: String = str(data.get("baseline", "")).strip_edges()
	if baseline_s == "":
		errors.append("baseline must be a non-empty string")
	var consts_v: Variant = data.get("constants", null)
	if not (consts_v is Dictionary):
		errors.append("constants must be a Dictionary")
		return errors
	var consts: Dictionary = consts_v as Dictionary
	for ck in _REQUIRED_CONSTANTS:
		if not consts.has(ck) or not _is_finite_num(consts[ck]):
			errors.append("constants.%s missing or non-numeric" % ck)
	if not errors.is_empty():
		return errors
	var c_cost: int = int(consts["dao_node_cost"])
	var m_prem: float = float(consts["dao_premium"])
	var n_min: int = int(consts["dao_node_min"])
	var n_max: int = int(consts["dao_node_max"])
	var k_min: int = int(consts["dao_keystone_min"])
	var k_max: int = int(consts["dao_keystone_max"])
	var cap_depth_min: int = int(consts["dao_capstone_depth"])
	var tol: float = float(consts["dao_node_tol"])
	var rate_cap: float = float(consts["dao_rate_cap_pct"])
	var req_purity_min: int = int(consts["dao_req_purity_min"])
	var shared_minor_max: int = int(consts["dao_shared_minor_max"])
	var art_share_max: float = float(consts["dao_art_share_max"])
	var two_art_max: int = int(consts["dao_two_art_max"])
	var glimpses_per_realm: int = int(consts["dao_glimpses_per_realm"])
	var offer_size: int = int(consts["dao_offer_size"])
	var open_min: int = int(consts["dao_open_min"])
	if c_cost < 1 or m_prem <= 0.0 or tol <= 0.0:
		errors.append("constants dao_node_cost, dao_premium, dao_node_tol must be positive")
	var req_open_min: int = offer_size + BASE_MAX_WAYS * glimpses_per_realm - 1
	if open_min < req_open_min:
		errors.append(
			(
				"AC-DAO-21: dao_open_min (%d) < dao_offer_size + %d*dao_glimpses_per_realm - 1 (%d)"
				% [open_min, BASE_MAX_WAYS, req_open_min]
			)
		)
	var w_small: float = m_prem * float(c_cost) * GRADE_SMALL
	var w_small_lo: float = w_small * (1.0 - tol) - 1e-6
	var w_small_hi: float = w_small * (1.0 + tol) + 1e-6
	var w_notable: float = m_prem * float(c_cost) * GRADE_NOTABLE
	var w_notable_lo: float = w_notable * (1.0 - tol) - 1e-6
	var w_notable_hi: float = w_notable * (1.0 + tol) + 1e-6
	var mean_floor: float = MEAN_FLOOR_FACTOR * m_prem * W_BAR_TARGET - 1e-6
	var ways_v: Variant = data.get("ways", null)
	if not (ways_v is Array) or (ways_v as Array).is_empty():
		errors.append("ways must be a non-empty Array")
		return errors
	var ways: Array = ways_v as Array
	var seen_ids: Dictionary = {}
	var seen_silhouettes: Dictionary = {}
	var prev_id: String = ""
	var has_prev_id: bool = false
	var open_count: int = 0
	var ways_with_art: int = 0
	var ways_with_two_arts: int = 0
	var unique_effects: Dictionary = {}  # effect_key -> [way_id, tier]
	var minor_hosts: Dictionary = {}  # effect_key -> Dictionary(way_id -> true)
	var minor_declared: Array = []  # [[where, eff, sorted_declared_array]]
	var capstones_by_ref: Dictionary = {}  # "way_id:node_id" -> node Dictionary
	var capstones_meta: Array = []  # [[way_id, ref, node]]
	for wi in ways.size():
		var wv: Variant = ways[wi]
		if not (wv is Dictionary):
			errors.append("ways[%d] must be a Dictionary" % wi)
			continue
		var raw_w: Dictionary = wv as Dictionary
		var w: Dictionary = raw_w
		if raw_w.has("nodes_pack") and not raw_w.has("nodes"):
			w = unpack_way(raw_w)
			if raw_w.has("node_count") and int(raw_w["node_count"]) != (w["nodes"] as Array).size():
				errors.append(
					(
						"%s: node_count %d != unpacked %d"
						% [str(raw_w.get("id", wi)), int(raw_w["node_count"]), (w["nodes"] as Array).size()]
					)
				)
			if raw_w.has("edge_count") and int(raw_w["edge_count"]) != (w["edges"] as Array).size():
				errors.append(
					(
						"%s: edge_count %d != unpacked %d"
						% [str(raw_w.get("id", wi)), int(raw_w["edge_count"]), (w["edges"] as Array).size()]
					)
				)
		var wid: String = str(w.get("id", ""))
		if wid == "":
			errors.append("ways[%d]: missing id" % wi)
			continue
		if seen_ids.has(wid):
			errors.append("duplicate Way id '%s'" % wid)
		seen_ids[wid] = true
		if has_prev_id and wid < prev_id:
			errors.append("ways not in canonical sorted id order: '%s' after '%s'" % [wid, prev_id])
		prev_id = wid
		has_prev_id = true
		for req_k in ["name", "title", "gloss", "summary", "category", "accent"]:
			if typeof(w.get(req_k, null)) != TYPE_STRING or str(w[req_k]).strip_edges() == "":
				errors.append("%s: missing or empty '%s'" % [wid, req_k])
		if w.has("silhouette"):
			var sil_s: String = str(w["silhouette"]).strip_edges()
			if sil_s == "":
				errors.append("%s: empty silhouette" % wid)
			elif seen_silhouettes.has(sil_s):
				errors.append("%s: reuses silhouette '%s' from '%s'" % [wid, sil_s, str(seen_silhouettes[sil_s])])
			else:
				seen_silhouettes[sil_s] = wid
		if _is_open_way(w):
			open_count += 1
		else:
			var req_v: Variant = w.get("req", {})
			if req_v is Dictionary:
				var req_d: Dictionary = req_v as Dictionary
				for grp in ["elements", "elements_any", "variants", "variant"]:
					var gv: Variant = req_d.get(grp, null)
					if gv is Dictionary:
						for ek in gv as Dictionary:
							var pv: Variant = (gv as Dictionary)[ek]
							if not _is_finite_num(pv) or float(pv) < float(req_purity_min):
								errors.append(
									(
										"%s: req.%s.%s (%s) < dao_req_purity_min (%d)"
										% [wid, grp, str(ek), str(pv), req_purity_min]
									)
								)
				if req_d.has("elements_at_least") and req_d["elements_at_least"] != null:
					var eal_v: Variant = req_d["elements_at_least"]
					if not (eal_v is Dictionary):
						errors.append("%s: req.elements_at_least must be a Dictionary" % wid)
					else:
						var eal_d: Dictionary = eal_v as Dictionary
						var cnt_v: Variant = eal_d.get("count", null)
						var pur_v: Variant = eal_d.get("purity", null)
						if not DataRegistry.is_json_int(cnt_v) or int(cnt_v) < 1 or int(cnt_v) > 5:
							errors.append(
								"%s: req.elements_at_least.count (%s) must be integer in [1, 5]" % [wid, str(cnt_v)]
							)
						if not _is_finite_num(pur_v) or float(pur_v) < float(req_purity_min):
							errors.append(
								(
									"%s: req.elements_at_least.purity (%s) < dao_req_purity_min (%d)"
									% [wid, str(pur_v), req_purity_min]
								)
							)
		var facet_ids: Dictionary = {}
		var facets_v: Variant = w.get("facets", null)
		if not (facets_v is Array) or (facets_v as Array).size() != 5:
			errors.append("%s: must have exactly 5 facets" % wid)
		else:
			for fi in (facets_v as Array).size():
				var fv: Variant = (facets_v as Array)[fi]
				if not (fv is Dictionary) or str((fv as Dictionary).get("id", "")).strip_edges() == "":
					errors.append("%s: facets[%d] missing id" % [wid, fi])
					continue
				var fid: String = str((fv as Dictionary)["id"])
				if facet_ids.has(fid):
					errors.append("%s: duplicate facet id '%s'" % [wid, fid])
				facet_ids[fid] = true
		var theme_stat_set: Dictionary = {}
		var ts_v: Variant = w.get("theme_stats", null)
		if not (ts_v is Array) or (ts_v as Array).is_empty():
			errors.append("%s: theme_stats must be a non-empty Array" % wid)
		else:
			for s_item in ts_v as Array:
				theme_stat_set[str(s_item)] = true
		var nodes_v: Variant = w.get("nodes", null)
		var edges_v: Variant = w.get("edges", null)
		if not (nodes_v is Array) or not (edges_v is Array):
			errors.append("%s: nodes and edges must be Arrays" % wid)
			continue
		var nodes_arr: Array = nodes_v as Array
		var edges_arr: Array = edges_v as Array
		var n_count: int = nodes_arr.size()
		if n_count < n_min or n_count > n_max:
			errors.append("%s: AC-DAO-01 node count %d outside [%d, %d]" % [wid, n_count, n_min, n_max])
		var node_by_id: Dictionary = {}
		var start_count: int = 0
		var xs := PackedFloat64Array()
		var ys := PackedFloat64Array()
		var id_to_idx: Dictionary = {}
		xs.resize(n_count)
		ys.resize(n_count)
		for ni in n_count:
			var nv: Variant = nodes_arr[ni]
			if not (nv is Dictionary):
				errors.append("%s: nodes[%d] must be a Dictionary" % [wid, ni])
				continue
			var n: Dictionary = nv as Dictionary
			var nid_v: Variant = n.get("id", null)
			if not DataRegistry.is_json_int(nid_v) or int(nid_v) < 0:
				errors.append("%s: nodes[%d] invalid id" % [wid, ni])
				continue
			var nid: int = int(nid_v)
			if node_by_id.has(nid):
				errors.append("%s: duplicate node id %d" % [wid, nid])
			node_by_id[nid] = n
			id_to_idx[nid] = ni
			if not _is_finite_num(n.get("x", null)) or not _is_finite_num(n.get("y", null)):
				errors.append("%s#%d: invalid x/y coordinates" % [wid, nid])
			else:
				xs[ni] = float(n["x"])
				ys[ni] = float(n["y"])
			var kind: String = str(n.get("kind", ""))
			if not _VALID_KINDS.has(kind):
				errors.append("%s#%d: invalid kind '%s'" % [wid, nid, kind])
			if kind == "start":
				start_count += 1
			elif not facet_ids.has(str(n.get("facet", ""))):
				errors.append("%s#%d: unknown facet '%s'" % [wid, nid, str(n.get("facet", ""))])
		var start_id_v: Variant = w.get("start_id", 0)
		var start_id: int = int(start_id_v) if DataRegistry.is_json_int(start_id_v) else -1
		if start_count != 1:
			errors.append("%s: expected 1 start node, got %d" % [wid, start_count])
		if not node_by_id.has(start_id) or str((node_by_id[start_id] as Dictionary).get("kind", "")) != "start":
			errors.append("%s: start_id %d must reference start node" % [wid, start_id])
		# Build undirected edge list and adjacency
		var eu := PackedInt32Array()
		var ev := PackedInt32Array()
		var seen_edges: Dictionary = {}
		var adj_lists: Array = []
		adj_lists.resize(n_count)
		for i in n_count:
			adj_lists[i] = PackedInt32Array()
		for ei in edges_arr.size():
			var e_item: Variant = edges_arr[ei]
			if not (e_item is Array) or (e_item as Array).size() != 2:
				errors.append("%s: edges[%d] invalid pair" % [wid, ei])
				continue
			var pair: Array = e_item as Array
			if not DataRegistry.is_json_int(pair[0]) or not DataRegistry.is_json_int(pair[1]):
				errors.append("%s: edges[%d] non-integer endpoint" % [wid, ei])
				continue
			var u_id: int = int(pair[0])
			var v_id: int = int(pair[1])
			if u_id == v_id or not id_to_idx.has(u_id) or not id_to_idx.has(v_id):
				errors.append("%s: edges[%d] invalid endpoints (%d, %d)" % [wid, ei, u_id, v_id])
				continue
			var a_idx: int = int(id_to_idx[u_id])
			var b_idx: int = int(id_to_idx[v_id])
			var lo_id: int = mini(u_id, v_id)
			var hi_id: int = maxi(u_id, v_id)
			var ekey: int = (lo_id << 20) | hi_id
			if seen_edges.has(ekey):
				errors.append("%s: duplicate edge (%d, %d)" % [wid, lo_id, hi_id])
				continue
			seen_edges[ekey] = true
			eu.append(a_idx)
			ev.append(b_idx)
			var la: PackedInt32Array = adj_lists[a_idx] as PackedInt32Array
			la.append(b_idx)
			adj_lists[a_idx] = la
			var lb: PackedInt32Array = adj_lists[b_idx] as PackedInt32Array
			lb.append(a_idx)
			adj_lists[b_idx] = lb
		# BFS reachability & depths from start_id (AC-DAO-27)
		var dist := PackedInt32Array()
		dist.resize(n_count)
		dist.fill(-1)
		if id_to_idx.has(start_id):
			var s_idx: int = int(id_to_idx[start_id])
			dist[s_idx] = 0
			var q := PackedInt32Array()
			q.resize(n_count)
			var qh: int = 0
			var qt: int = 0
			q[qt] = s_idx
			qt += 1
			while qh < qt:
				var u_i: int = q[qh]
				qh += 1
				var du: int = dist[u_i] + 1
				var nb: PackedInt32Array = adj_lists[u_i] as PackedInt32Array
				for v_i in nb:
					if dist[v_i] == -1:
						dist[v_i] = du
						q[qt] = v_i
						qt += 1
			var unreached: int = 0
			for i in n_count:
				if dist[i] == -1:
					unreached += 1
			if unreached > 0:
				errors.append("%s: AC-DAO-27 %d unreachable nodes from start" % [wid, unreached])
		# Geometry: spacing >= 0.6, zero edge crossings, zero grazing (AC-DAO-27)
		var min_sp_sq: float = (MIN_SPACING - 1e-6) * (MIN_SPACING - 1e-6)
		var spacing_bad: int = 0
		for i in n_count:
			var xi: float = xs[i]
			var yi: float = ys[i]
			for j in range(i + 1, n_count):
				var dx: float = xi - xs[j]
				var dy: float = yi - ys[j]
				if dx * dx + dy * dy < min_sp_sq:
					spacing_bad += 1
					if spacing_bad == 1:
						errors.append(
							(
								"%s: AC-DAO-27 spacing %.3f < %.2f between idx %d and %d"
								% [wid, sqrt(dx * dx + dy * dy), MIN_SPACING, i, j]
							)
						)
		var edge_count: int = eu.size()
		var crossings: int = 0
		for i in edge_count:
			var a1: int = eu[i]
			var b1: int = ev[i]
			var x1: float = xs[a1]
			var y1: float = ys[a1]
			var x2: float = xs[b1]
			var y2: float = ys[b1]
			var minx1: float = minf(x1, x2)
			var maxx1: float = maxf(x1, x2)
			var miny1: float = minf(y1, y2)
			var maxy1: float = maxf(y1, y2)
			for j in range(i + 1, edge_count):
				var a2: int = eu[j]
				var b2: int = ev[j]
				if a1 == a2 or a1 == b2 or b1 == a2 or b1 == b2:
					continue
				var x3: float = xs[a2]
				var y3: float = ys[a2]
				var x4: float = xs[b2]
				var y4: float = ys[b2]
				if maxx1 < minf(x3, x4) or maxf(x3, x4) < minx1 or maxy1 < minf(y3, y4) or maxf(y3, y4) < miny1:
					continue
				if _seg_cross(x1, y1, x2, y2, x3, y3, x4, y4):
					crossings += 1
					if crossings == 1:
						errors.append("%s: AC-DAO-27 crossing edges (%d,%d) x (%d,%d)" % [wid, a1, b1, a2, b2])
		var graze_sq: float = GRAZE_THRESHOLD * GRAZE_THRESHOLD
		var grazings: int = 0
		for i in edge_count:
			var a1: int = eu[i]
			var b1: int = ev[i]
			var x1: float = xs[a1]
			var y1: float = ys[a1]
			var x2: float = xs[b1]
			var y2: float = ys[b1]
			for k in n_count:
				if k == a1 or k == b1:
					continue
				if _pseg_sq(xs[k], ys[k], x1, y1, x2, y2) < graze_sq:
					grazings += 1
					if grazings == 1:
						errors.append("%s: AC-DAO-27 node idx %d sits on edge (%d,%d)" % [wid, k, a1, b1])
		# Node-level W bands, slot table, rate cap, forbidden stats, theme_stats
		var priced_w_sum: float = 0.0
		var priced_count: int = 0
		var cult_speed_sum: float = 0.0
		var capstones_count: int = 0
		var cap_shift_count: int = 0
		var facet_majors: Dictionary = {}
		var facet_minors: Dictionary = {}
		var facet_arts: Dictionary = {}
		var way_arts: int = 0
		var way_shared_minors: int = 0
		for ni in n_count:
			var nv: Variant = nodes_arr[ni]
			if not (nv is Dictionary):
				continue
			var n: Dictionary = nv as Dictionary
			var nid: int = int(n.get("id", -1))
			var kind: String = str(n.get("kind", ""))
			var fid: String = str(n.get("facet", ""))
			var where: String = "%s#%d" % [wid, nid]
			var mods_v: Variant = n.get("mods", [])
			var mods_arr: Array = mods_v as Array if mods_v is Array else []
			var has_effect: bool = n.has("effect") and n["effect"] != null and str(n["effect"]) != ""
			var has_art: bool = (
				n.has("art") and n["art"] != null and (typeof(n["art"]) != TYPE_STRING or str(n["art"]) != "")
			)
			var rare_on_node: int = 0
			var node_w: float = 0.0
			for mi in mods_arr.size():
				var mv: Variant = mods_arr[mi]
				if not (mv is Dictionary):
					errors.append("%s: mods[%d] must be a Dictionary" % [where, mi])
					continue
				var m: Dictionary = mv as Dictionary
				var st: String = str(m.get("stat", ""))
				if st == "" or not _is_finite_num(m.get("value", null)) or not _is_finite_num(m.get("w", null)):
					errors.append("%s: mods[%d] missing valid stat/value/w" % [where, mi])
					continue
				if _is_forbidden_stat(st):
					errors.append("%s: AC-DAO-22 forbidden cap-raise or root-multiplier stat '%s'" % [where, st])
				if _RARE_STATS.has(st):
					rare_on_node += 1
					if kind != "capstone":
						errors.append("%s: AC-DAO-22 rare stat '%s' forbidden on %s" % [where, st, kind])
				elif not theme_stat_set.has(st):
					errors.append("%s: AC-DAO-23 stat '%s' not in %s.theme_stats" % [where, st, wid])
				if has_known_stats and not known_stats.has(st) and not _RARE_STATS.has(st):
					errors.append("%s: stat '%s' not in character_stat_labels.json" % [where, st])
				if st == "cultivation_speed_pct":
					cult_speed_sum += float(m["value"])
				node_w += float(m["w"])
			if n.get("rare_mods", null) is Array:
				var rm_sz: int = (n["rare_mods"] as Array).size()
				rare_on_node += rm_sz
				if kind != "capstone" and rm_sz > 0:
					errors.append("%s: rare_mods allowed only on capstones" % where)
			if kind == "start":
				if has_effect or has_art:
					errors.append("%s: AC-DAO-28 start node cannot carry Effect or art" % where)
			elif kind == "road" or kind == "small":
				if has_effect or has_art:
					errors.append("%s: AC-DAO-28 %s node cannot carry Effect or art" % [where, kind])
				if mods_arr.is_empty():
					errors.append("%s: AC-DAO-01 %s node must carry stat lines" % [where, kind])
				elif node_w < w_small_lo or node_w > w_small_hi:
					errors.append(
						"%s: AC-DAO-01 %s W=%.3f outside [%.2f, %.2f]" % [where, kind, node_w, w_small_lo, w_small_hi]
					)
				priced_w_sum += node_w
				priced_count += 1
			elif kind == "notable":
				if has_effect and has_art:
					errors.append("%s: AC-DAO-28 notable cannot carry both Effect and art" % where)
				elif has_effect:
					var eff: String = str(n["effect"])
					var tier: String = str(n.get("effect_tier", ""))
					if not _VALID_NOTABLE_TIERS.has(tier):
						errors.append(
							"%s: AC-DAO-28 notable effect_tier must be major/minor (got '%s')" % [where, tier]
						)
					var hosts_v: Variant = n.get("hosts", [])
					if not (hosts_v is Array) or not (hosts_v as Array).has("dao"):
						errors.append("%s: AC-DAO-28 Effect '%s' must list 'dao' in hosts" % [where, eff])
					var hdao_v: Variant = n.get("host_dao", [wid])
					var hdao_arr: Array = hdao_v as Array if hdao_v is Array else []
					if not hdao_arr.has(wid):
						errors.append("%s: AC-DAO-23 Effect '%s' host_dao must include '%s'" % [where, eff, wid])
					if tier == "major":
						facet_majors[fid] = int(facet_majors.get(fid, 0)) + 1
						if unique_effects.has(eff):
							var prev_u: Array = unique_effects[eff] as Array
							errors.append(
								(
									"%s: AC-DAO-23 major Effect '%s' duplicates %s in '%s'"
									% [where, eff, str(prev_u[1]), str(prev_u[0])]
								)
							)
						else:
							unique_effects[eff] = [wid, "major"]
						if hdao_arr.size() > 1:
							errors.append("%s: AC-DAO-23 major Effect '%s' cannot be shared across Ways" % [where, eff])
					elif tier == "minor":
						facet_minors[fid] = int(facet_minors.get(fid, 0)) + 1
						if unique_effects.has(eff):
							var prev_u2: Array = unique_effects[eff] as Array
							errors.append(
								(
									"%s: AC-DAO-23 minor Effect '%s' collides with %s in '%s'"
									% [where, eff, str(prev_u2[1]), str(prev_u2[0])]
								)
							)
						if not minor_hosts.has(eff):
							minor_hosts[eff] = {}
						(minor_hosts[eff] as Dictionary)[wid] = true
						var dec_sorted: Array[String] = []
						for h_item in hdao_arr:
							dec_sorted.append(str(h_item))
						dec_sorted.sort()
						minor_declared.append([where, eff, dec_sorted])
						var is_shared: bool = bool(n.get("shared_minor", false)) or hdao_arr.size() > 1
						if is_shared:
							way_shared_minors += 1
				elif has_art:
					facet_arts[fid] = int(facet_arts.get(fid, 0)) + 1
					way_arts += 1
					var rider_n: int = _validate_art_record(n["art"], where, errors)
					facet_minors[fid] = int(facet_minors.get(fid, 0)) + rider_n
				else:
					if mods_arr.is_empty():
						errors.append("%s: AC-DAO-01 stat notable must carry stat lines" % where)
					elif node_w < w_notable_lo or node_w > w_notable_hi:
						errors.append(
							(
								"%s: AC-DAO-01 notable W=%.3f outside [%.2f, %.2f]"
								% [where, node_w, w_notable_lo, w_notable_hi]
							)
						)
					priced_w_sum += node_w
					priced_count += 1
			elif kind == "capstone":
				capstones_count += 1
				if dist[ni] >= 0 and dist[ni] < cap_depth_min:
					errors.append(
						"%s: AC-DAO-27 capstone depth %d < dao_capstone_depth (%d)" % [where, dist[ni], cap_depth_min]
					)
				var cap_eff: String = str(n.get("effect", ""))
				if typeof(n.get("effect", null)) != TYPE_STRING or cap_eff.strip_edges() == "":
					errors.append("%s: AC-DAO-28 capstone must carry one valid Effect key" % where)
				if (
					n.has("extra_effects")
					and n["extra_effects"] is Array
					and not (n["extra_effects"] as Array).is_empty()
				):
					errors.append("%s: AC-DAO-28 capstone cannot carry multiple Effects" % where)
				var cap_tier: String = str(n.get("effect_tier", ""))
				if not _VALID_CAPSTONE_TIERS.has(cap_tier):
					errors.append(
						"%s: AC-DAO-28 capstone effect_tier must be keystone/enabler (got '%s')" % [where, cap_tier]
					)
				if typeof(n.get("closes", null)) != TYPE_STRING or str(n["closes"]).strip_edges() == "":
					errors.append("%s: AC-DAO-28 capstone must declare non-empty 'closes'" % where)
				var cap_hosts_v: Variant = n.get("hosts", [])
				if not (cap_hosts_v is Array) or not (cap_hosts_v as Array).has("dao"):
					errors.append("%s: AC-DAO-28 capstone Effect '%s' must list 'dao' in hosts" % [where, cap_eff])
				if rare_on_node > 1:
					errors.append("%s: AC-DAO-28 capstone has %d rare modifiers (max 1)" % [where, rare_on_node])
				if bool(n.get("cap_shift", false)):
					cap_shift_count += 1
				if cap_eff != "":
					if unique_effects.has(cap_eff):
						var prev_c: Array = unique_effects[cap_eff] as Array
						errors.append(
							(
								"%s: AC-DAO-23 capstone Effect '%s' duplicates %s in '%s'"
								% [where, cap_eff, str(prev_c[1]), str(prev_c[0])]
							)
						)
					else:
						unique_effects[cap_eff] = [wid, cap_tier]
				var ref_s: String = "%s:%d" % [wid, nid]
				capstones_by_ref[ref_s] = n
				capstones_meta.append([wid, ref_s, n])
		if capstones_count < k_min or capstones_count > k_max:
			errors.append("%s: AC-DAO-27 capstone count %d outside [%d, %d]" % [wid, capstones_count, k_min, k_max])
		if cap_shift_count > 1:
			errors.append("%s: at most 1 cap-shift capstone allowed (got %d)" % [wid, cap_shift_count])
		if priced_count == 0:
			errors.append("%s: AC-DAO-01 has 0 priced stat nodes" % wid)
		else:
			var mean_wpt: float = (priced_w_sum / float(c_cost)) / float(priced_count)
			if mean_wpt < mean_floor:
				errors.append("%s: AC-DAO-01 priced mean %.3f W/pt < floor %.3f W/pt" % [wid, mean_wpt, mean_floor])
		for fid_k in facet_ids:
			var fk: String = str(fid_k)
			if int(facet_majors.get(fk, 0)) > 1:
				errors.append("%s.%s: AC-DAO-28 %d major Effects (max 1)" % [wid, fk, int(facet_majors[fk])])
			if int(facet_minors.get(fk, 0)) > 2:
				errors.append("%s.%s: AC-DAO-28 %d minor Effects (max 2)" % [wid, fk, int(facet_minors[fk])])
			if int(facet_arts.get(fk, 0)) > 1:
				errors.append("%s.%s: AC-DAO-28 %d arts in one facet (max 1)" % [wid, fk, int(facet_arts[fk])])
		if way_shared_minors > shared_minor_max:
			errors.append("%s: AC-DAO-23 %d shared minor Effects (max %d)" % [wid, way_shared_minors, shared_minor_max])
		var two_art_ok: bool = bool(w.get("two_art_exception", false))
		if way_arts > 2 or (way_arts == 2 and not two_art_ok):
			errors.append(
				"%s: AC-DAO-28 %d arts exceeds limit (two_art_exception=%s)" % [wid, way_arts, str(two_art_ok)]
			)
		if way_arts >= 1:
			ways_with_art += 1
		if way_arts == 2:
			ways_with_two_arts += 1
		if cult_speed_sum > rate_cap + 1e-6:
			errors.append("%s: AC-DAO-26 cultivation_speed_pct sum %.2f%% > %.2f%%" % [wid, cult_speed_sum, rate_cap])
	# Catalogue-wide invariants
	if open_count < open_min:
		errors.append("AC-DAO-21: only %d open Ways, need >= dao_open_min (%d)" % [open_count, open_min])
	var art_share: float = float(ways_with_art) / float(ways.size())
	if art_share > art_share_max + 1e-9:
		errors.append("AC-DAO-28: art-holding Way share %.3f > dao_art_share_max (%.3f)" % [art_share, art_share_max])
	if ways_with_two_arts > two_art_max:
		errors.append("AC-DAO-28: %d Ways hold 2 arts > dao_two_art_max (%d)" % [ways_with_two_arts, two_art_max])
	# Shared minor host_dao consistency
	for item in minor_declared:
		var md: Array = item as Array
		var m_where: String = str(md[0])
		var m_eff: String = str(md[1])
		var dec_arr: Array = md[2] as Array
		var actual_dict: Dictionary = minor_hosts.get(m_eff, {}) as Dictionary
		var actual_sorted: Array[String] = []
		for hk in actual_dict:
			actual_sorted.append(str(hk))
		actual_sorted.sort()
		if actual_sorted.size() > 1 and dec_arr != actual_sorted:
			errors.append(
				(
					"%s: AC-DAO-23 shared minor '%s' host_dao %s != actual %s"
					% [m_where, m_eff, str(dec_arr), str(actual_sorted)]
				)
			)
		if unique_effects.has(m_eff):
			var prev_m: Array = unique_effects[m_eff] as Array
			errors.append(
				(
					"%s: AC-DAO-23 minor Effect '%s' collides with %s in '%s'"
					% [m_where, m_eff, str(prev_m[1]), str(prev_m[0])]
				)
			)
	# Symmetric rival declarations & cross-Way contradiction check
	for cm in capstones_meta:
		var rec: Array = cm as Array
		var ref_a: String = str(rec[1])
		var cap_n: Dictionary = rec[2] as Dictionary
		var rivals_v: Variant = cap_n.get("rivals", [])
		if not (rivals_v is Array):
			errors.append("%s: rivals must be an Array" % ref_a)
			continue
		for other_v in rivals_v as Array:
			var other_ref: String = str(other_v)
			if not capstones_by_ref.has(other_ref):
				errors.append("%s: AC-DAO-28 rival '%s' does not reference an existing capstone" % [ref_a, other_ref])
				continue
			if other_ref == ref_a:
				errors.append("%s: AC-DAO-28 capstone cannot be its own rival" % ref_a)
				continue
			var other_rivals_v: Variant = (capstones_by_ref[other_ref] as Dictionary).get("rivals", [])
			if not (other_rivals_v is Array) or not (other_rivals_v as Array).has(ref_a):
				errors.append(
					"%s: AC-DAO-28 asymmetric rival — '%s' does not list '%s' back" % [ref_a, other_ref, ref_a]
				)
	for i in capstones_meta.size():
		var rec_i: Array = capstones_meta[i] as Array
		var wi_s: String = str(rec_i[0])
		var ref_i: String = str(rec_i[1])
		var ni: Dictionary = rec_i[2] as Dictionary
		var r_i_v: Variant = ni.get("rivals", [])
		var r_i: Array = r_i_v as Array if r_i_v is Array else []
		for j in range(i + 1, capstones_meta.size()):
			var rec_j: Array = capstones_meta[j] as Array
			var wj_s: String = str(rec_j[0])
			if wi_s == wj_s:
				continue
			var ref_j: String = str(rec_j[1])
			var nj: Dictionary = rec_j[2] as Dictionary
			if _capstone_contradicts(ni, nj):
				var r_j_v: Variant = nj.get("rivals", [])
				var r_j: Array = r_j_v as Array if r_j_v is Array else []
				if not r_i.has(ref_j) or not r_j.has(ref_i):
					errors.append(
						(
							"AC-DAO-28: cross-Way contradictory capstones %s and %s must be marked symmetric rivals"
							% [ref_i, ref_j]
						)
					)
	return errors


## Flat skill-point cost per Way node (`dao_node_cost`, default 2; Locked Ruling A1).
## Canonical L10n key for the Way slot permanence notice (chosen Way slots remain permanent; within-Way leaf nodes may be respeced via `unallocate_way_node`).
const NODE_PERMANENT_NOTE_KEY := "ui.dao_do.way_nodes_permanent_note"


## Returns the L10n key noting that chosen Way slots are permanent (within-Way leaf nodes may be respeced via `unallocate_way_node`).
static func permanent_node_note_key() -> String:
	return NODE_PERMANENT_NOTE_KEY


static func node_cost(gd: GameData = null) -> int:
	if gd == null:
		return 2
	return maxi(1, int(constants(gd).get("dao_node_cost", 2)))


## Minimum realm index that allows a Way glimpse (`dao_glimpse_realm_min`, default 1 = Foundation Establishment).
static func glimpse_realm_min(gd: GameData = null) -> int:
	if gd == null:
		return 1
	return int(constants(gd).get("dao_glimpse_realm_min", 1))


## Glimpse allowance per realm (`dao_glimpses_per_realm`, default 1).
static func glimpses_per_realm(gd: GameData = null) -> int:
	if gd == null:
		return 1
	return maxi(0, int(constants(gd).get("dao_glimpses_per_realm", 1)))


## Base number of Ways offered per glimpse (`dao_offer_size`, default 3).
static func offer_size(gd: GameData = null) -> int:
	if gd == null:
		return 3
	return maxi(1, int(constants(gd).get("dao_offer_size", 3)))


## Minimum element/variant purity required by Way requirements (`dao_req_purity_min`, default 30).
static func req_purity_min(gd: GameData = null) -> float:
	if gd == null:
		return 30.0
	return float(constants(gd).get("dao_req_purity_min", 30.0))


## Total skill points spent inside one Way [param way_id] on [param c] (excludes free start_id).
static func points_spent_in(c: Character, gd: GameData, way_id: String) -> int:
	if c == null or c.way_nodes_open.is_empty() or not c.way_nodes_open.has(way_id):
		return 0
	var raw_arr: Variant = c.way_nodes_open.get(way_id, null)
	if not (raw_arr is Array) or (raw_arr as Array).is_empty():
		return 0
	var start_id: int = int(way(gd, way_id).get("start_id", 0)) if gd != null else 0
	var seen: Dictionary = {}
	var bought: int = 0
	for raw_nid in raw_arr as Array:
		var nid: int = int(raw_nid)
		if nid != start_id and not seen.has(nid):
			seen[nid] = true
			bought += 1
	return bought * node_cost(gd)


## Total skill points spent across all Ways on [param c] (O(1) fast-exit when empty; AC-DAO-08).
static func points_spent_total(c: Character, gd: GameData = null) -> int:
	if c == null or c.way_nodes_open.is_empty():
		return 0
	var cost: int = node_cost(gd)
	var total: int = 0
	for raw_wid in c.way_nodes_open.keys():
		var wid: String = str(raw_wid)
		var raw_arr: Variant = c.way_nodes_open.get(raw_wid, null)
		if not (raw_arr is Array) or (raw_arr as Array).is_empty():
			continue
		var start_id: int = int(way(gd, wid).get("start_id", 0)) if gd != null else 0
		var seen: Dictionary = {}
		var bought: int = 0
		for raw_nid in raw_arr as Array:
			var nid: int = int(raw_nid)
			if nid != start_id and not seen.has(nid):
				seen[nid] = true
				bought += 1
		total += bought * cost
	return total


## Derives the current state of [param way_id] for [param c]: `"unknown"` | `"glimpsed"` | `"keystoned"` | `"mastered"` (never stored; AC-DAO-14, AC-DAO-24).
static func way_state(c: Character, gd: GameData, way_id: String) -> String:
	if c == null or not c.ways_unlocked.has(way_id):
		return "unknown"
	var nodes_arr: Array = way_nodes(gd, way_id)
	if nodes_arr.is_empty():
		return "glimpsed"
	var w: Dictionary = way(gd, way_id)
	var start_id: int = int(w.get("start_id", 0))
	var open_set: Dictionary = _open_set_for(c, way_id, start_id)
	var held_caps: Dictionary = held_capstones(c, gd)
	var by_ref: Dictionary = held_caps["by_ref"] as Dictionary
	var by_eff: Dictionary = held_caps["by_effect"] as Dictionary
	var has_capstone: bool = false
	var all_buyable_open: bool = true
	for nv in nodes_arr:
		if not (nv is Dictionary):
			continue
		var nd: Dictionary = nv as Dictionary
		var nid: int = int(nd.get("id", -1))
		if open_set.has(nid):
			if str(nd.get("kind", "")) == "capstone":
				has_capstone = true
		else:
			if (
				str(nd.get("kind", "")) == "capstone"
				and not _rival_conflict_with(way_id, nd, by_ref, by_eff).is_empty()
			):
				continue
			all_buyable_open = false
	if all_buyable_open:
		return "mastered"
	if has_capstone:
		return "keystoned"
	return "glimpsed"


## True iff [param c] has opened Phân Thân's capstone *The Avatar Walks* (`Hóa Thân Hành Thế`),
static func has_avatar_fifth_dao(c: Character, gd: GameData) -> bool:
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return false
	if not c.ways_unlocked.has(AVATAR_WAY_ID):
		return false
	var arr_v: Variant = c.way_nodes_open.get(AVATAR_WAY_ID, null)
	if not (arr_v is Array) or (arr_v as Array).is_empty():
		return false
	var g: Dictionary = _graph_for(gd, AVATAR_WAY_ID)
	if g.is_empty():
		return false
	var fx_map: Dictionary = g["effect_by_id"] as Dictionary
	if fx_map.is_empty():
		return false
	for raw_nid in arr_v as Array:
		if str(fx_map.get(int(raw_nid), "")) == AVATAR_CAPSTONE_EFFECT:
			return true
	return false


## Alias for [method has_avatar_fifth_dao] (`R15b`).
static func has_avatar_walks(c: Character, gd: GameData) -> bool:
	return has_avatar_fifth_dao(c, gd)


## Maximum number of Ways [param c] may unlock: `5` with *The Avatar Walks*, else `4` (`R15b`).
static func max_ways(c: Character, gd: GameData) -> int:
	return AVATAR_MAX_WAYS if has_avatar_fifth_dao(c, gd) else BASE_MAX_WAYS


## Stat-line multiplier for Way [param way_id] on [param c]: `0.5` for the Avatar's 5th Dao, else `1.0` (`R15b`).
static func way_stat_scale(c: Character, way_id: String) -> float:
	if c != null and c.avatar_way_id != "" and way_id == c.avatar_way_id:
		return AVATAR_STAT_SCALE
	return 1.0


## Returns the active glimpse allowance slot key for [param c]: - `str(c.realm_index)` when this realm's normal glimpse is unused,
static func glimpse_slot_key(c: Character, gd: GameData) -> String:
	if c == null or gd == null:
		return ""
	if c.realm_index < glimpse_realm_min(gd):
		return ""
	if glimpses_per_realm(gd) <= 0:
		return ""
	if c.ways_unlocked.size() >= max_ways(c, gd):
		return ""
	var rkey: String = str(c.realm_index)
	if not bool(c.way_glimpses_used.get(rkey, false)):
		return rkey
	if (
		has_avatar_fifth_dao(c, gd)
		and c.avatar_way_id == ""
		and not bool(c.way_glimpses_used.get(AVATAR_GLIMPSE_KEY, false))
	):
		return AVATAR_GLIMPSE_KEY
	return ""


## True iff [param c] may receive a Way glimpse in their current realm (`r >= dao_glimpse_realm_min`,
static func can_glimpse(c: Character, gd: GameData) -> bool:
	return glimpse_slot_key(c, gd) != ""


## Fast record-level check on [code]rec.ways_unlocked[/code] (zero [Character] allocation).
static func has_way_rec(
	rec: Dictionary, gd: GameData, way_id: String = "", category: String = "", min_count: int = 1
) -> bool:
	if rec.is_empty():
		return false
	var wu_v: Variant = rec.get("ways_unlocked", null)
	var wu: Array = wu_v as Array if wu_v is Array else []
	var wid_want: String = way_id.strip_edges()
	var cat_want: String = category.strip_edges()
	var need: int = maxi(1, min_count)
	if wid_want != "":
		if not wu.has(wid_want):
			return false
		if cat_want != "":
			if gd == null:
				return false
			var w: Dictionary = way(gd, wid_want)
			if w.is_empty() or str(w.get("category", "")) != cat_want:
				return false
		return true
	if wu.is_empty():
		return false
	var seen: Dictionary = {}
	var matched: int = 0
	for raw_w in wu:
		var ws: String = str(raw_w).strip_edges()
		if ws == "" or seen.has(ws):
			continue
		seen[ws] = true
		if cat_want != "":
			if gd == null:
				continue
			var w: Dictionary = way(gd, ws)
			if w.is_empty() or str(w.get("category", "")) != cat_want:
				continue
		matched += 1
		if matched >= need:
			return true
	return false


## True iff [param c] currently has an open glimpse slot (realm allowance or Track C R15b `"avatar"`
static func can_glimpse_way(c: Character, gd: GameData, way_id: String = "", category: String = "") -> bool:
	if c == null or gd == null or c.is_beast:
		return false
	if not can_glimpse(c, gd):
		return false
	var wid_want: String = way_id.strip_edges()
	var cat_want: String = category.strip_edges()
	if wid_want != "":
		if c.ways_unlocked.has(wid_want):
			return false
		var w: Dictionary = way(gd, wid_want)
		if w.is_empty():
			return false
		if cat_want != "" and str(w.get("category", "")) != cat_want:
			return false
		return meets_requirement(c, gd, w)
	var elig: Array = eligible_ways(c, gd)
	if elig.is_empty():
		return false
	if cat_want == "":
		return true
	for raw_wid in elig:
		var w: Dictionary = way(gd, str(raw_wid))
		if not w.is_empty() and str(w.get("category", "")) == cat_want:
			return true
	return false


## True iff [param c] currently satisfies [param way_dict]'s root/technique requirement
static func meets_requirement(c: Character, gd: GameData, way_dict: Dictionary) -> bool:
	if c == null or way_dict.is_empty():
		return false
	var req_v: Variant = way_dict.get("req", null)
	if not (req_v is Dictionary) or (req_v as Dictionary).is_empty():
		return true
	var req: Dictionary = req_v as Dictionary
	var pmin_default: float = req_purity_min(gd)
	var elems_v: Variant = req.get("elements", null)
	if elems_v is Dictionary:
		for ek in elems_v as Dictionary:
			var need: float = maxf(pmin_default, float((elems_v as Dictionary)[ek]))
			if c.linh_can == null or c.linh_can.purity(str(ek)) < need - 1e-6:
				return false
	var elems_any_v: Variant = req.get("elements_any", null)
	if elems_any_v is Dictionary and not (elems_any_v as Dictionary).is_empty():
		var matched_any: bool = false
		if c.linh_can != null:
			for ek in elems_any_v as Dictionary:
				var need_any: float = maxf(pmin_default, float((elems_any_v as Dictionary)[ek]))
				if c.linh_can.purity(str(ek)) >= need_any - 1e-6:
					matched_any = true
					break
		if not matched_any:
			return false
	for v_key in ["variants", "variant"]:
		var vars_v: Variant = req.get(v_key, null)
		if vars_v is Dictionary:
			for vk in vars_v as Dictionary:
				var vks: String = str(vk)
				var need_v: float = maxf(pmin_default, float((vars_v as Dictionary)[vk]))
				if c.linh_can == null or not c.linh_can.variants.has(vks) or c.linh_can.purity(vks) < need_v - 1e-6:
					return false
		elif vars_v is Array:
			for vk in vars_v as Array:
				var vks: String = str(vk)
				if (
					c.linh_can == null
					or not c.linh_can.variants.has(vks)
					or c.linh_can.purity(vks) < pmin_default - 1e-6
				):
					return false
	var eal_v: Variant = req.get("elements_at_least", null)
	if eal_v is Dictionary and not (eal_v as Dictionary).is_empty():
		var eal_d: Dictionary = eal_v as Dictionary
		var need_cnt: int = int(eal_d.get("count", 0))
		var need_pur: float = maxf(pmin_default, float(eal_d.get("purity", pmin_default)))
		if need_cnt > 0:
			if c.linh_can == null:
				return false
			var eal_ok: int = 0
			var eal_cycle: Array = gd.element_cycle() if gd != null else ["kim", "moc", "thuy", "hoa", "tho"]
			for el in eal_cycle:
				if c.linh_can.purity(str(el)) >= need_pur - 1e-6:
					eal_ok += 1
			if eal_ok < need_cnt:
				return false
	var min_base: int = int(req.get("min_base_elements", 0))
	if min_base > 0:
		if c.linh_can == null:
			return false
		var base_ok: int = 0
		var cycle: Array = gd.element_cycle() if gd != null else ["kim", "moc", "thuy", "hoa", "tho"]
		for el in cycle:
			if c.linh_can.purity(str(el)) >= pmin_default - 1e-6:
				base_ok += 1
		if base_ok < min_base:
			return false
	var tks_v: Variant = req.get("tech_kinds", null)
	if tks_v is Array and not (tks_v as Array).is_empty():
		var wanted: Array = tks_v as Array
		var matched_tk: bool = false
		for tk_key in c.techniques:
			var entry: Variant = c.techniques[tk_key]
			if entry is Dictionary:
				var def_d: Dictionary = Dictionary((entry as Dictionary).get("def", {}))
				var tk_val: String = str(def_d.get("tech_kind", def_d.get("kind", "")))
				if wanted.has(tk_val):
					matched_tk = true
					break
		if not matched_tk:
			return false
	return true


## Returns all Ways [param c] qualifies for and has not yet glimpsed, in canonical sorted `dao.json` ID order.
static func eligible_ways(c: Character, gd: GameData) -> Array:
	var out: Array = []
	if c == null or gd == null:
		return out
	var unlocked_set: Dictionary = {}
	for wid in c.ways_unlocked:
		unlocked_set[str(wid)] = true
	for wid_s in way_ids(gd):
		var wid: String = str(wid_s)
		if unlocked_set.has(wid):
			continue
		var w: Dictionary = way(gd, wid)
		if meets_requirement(c, gd, w):
			out.append(wid)
	return out


## Audits every purchasable (`notable`/`capstone`) Way node in `dao.json` against `combat_effects.json`.
## Returns an Array of `{way_id, node_id, kind, effect}` for any node that grants neither stat mods,
## nor an art, nor a live combat effect (`records`/`static`/`reserve`/`free_slots`/`pool_more`/`unscoped_to_scope`),
## nor a GDScript-handled effect (`MP-04` zero-dead-node guard).
static func audit_dead_nodes(gd: GameData) -> Array:
	var dead: Array = []
	if gd == null or gd.registry == null or not gd.registry.has_file(DATA_FILE):
		return dead
	var ce_map: Dictionary = {}
	if gd.registry.has_file("combat_effects"):
		ce_map = Dictionary(gd.file("combat_effects").get("effects", {}))
	for wid in way_ids(gd):
		for raw_n in way_nodes(gd, wid):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			var kind: String = str(nd.get("kind", ""))
			if kind != "notable" and kind != "capstone":
				continue
			var mods_v: Variant = nd.get("mods", [])
			if mods_v is Array and not (mods_v as Array).is_empty():
				continue
			var art_v: Variant = nd.get("art", "")
			if art_v != null and str(art_v).strip_edges() != "":
				continue
			var eff: String = str(nd.get("effect", "")).strip_edges()
			if eff != "" and GDSCRIPT_HANDLED_EFFECTS.has(eff):
				continue
			var live_ce: bool = false
			if eff != "" and ce_map.has(eff) and ce_map[eff] is Dictionary:
				var rec: Dictionary = ce_map[eff] as Dictionary
				if not bool(rec.get("not_run", false)):
					var has_rec: bool = rec.get("records", null) is Array and not (rec["records"] as Array).is_empty()
					var has_static: bool = rec.get("static", null) is Dictionary and not (rec["static"] as Dictionary).is_empty()
					var has_reserve: bool = rec.get("reserve", null) is Dictionary and not (rec["reserve"] as Dictionary).is_empty()
					var has_special: bool = rec.has("free_slots") or rec.has("pool_more") or rec.has("unscoped_to_scope")
					live_ce = has_rec or has_static or has_reserve or has_special
			if not live_ce:
				dead.append({"way_id": wid, "node_id": int(nd.get("id", -1)), "kind": kind, "effect": eff})
	return dead


## Returns cached affinity metadata `{category, theme_stats, theme_count, req_elems, scopes}` for [param wid].
static func _way_affinity_profile(cat: Dictionary, wid: String) -> Dictionary:
	var profiles: Dictionary = cat.get("affinity_profiles", {}) as Dictionary
	if profiles.has(wid):
		return profiles[wid] as Dictionary
	var by_id: Dictionary = cat.get("way_by_id", {}) as Dictionary
	var w_v: Variant = by_id.get(wid, null)
	if not (w_v is Dictionary):
		return {}
	var w: Dictionary = w_v as Dictionary
	var tstats: Dictionary = {}
	for raw_st in Array(w.get("theme_stats", [])):
		var sts: String = str(raw_st)
		if sts != "":
			tstats[sts] = true
	var req_elems: Dictionary = {}
	var req_v: Variant = w.get("req", null)
	if req_v is Dictionary:
		var req_d: Dictionary = req_v as Dictionary
		for grp in ["elements", "elements_any", "variants", "variant"]:
			var gv: Variant = req_d.get(grp, null)
			if gv is Dictionary:
				for rk in (gv as Dictionary).keys():
					req_elems[str(rk)] = true
			elif gv is Array:
				for rk in gv as Array:
					req_elems[str(rk)] = true
	var scopes: Dictionary = {}
	var mp_str: String = str(w.get("mods_pack", ""))
	if mp_str != "":
		for line in mp_str.split("\n"):
			if line == "":
				continue
			for entry in line.split(";"):
				var parts: PackedStringArray = entry.split(":")
				if parts.size() >= 4 and parts[3] != "":
					for sc in parts[3].split(","):
						var sc_s: String = sc.strip_edges()
						if sc_s != "":
							scopes[sc_s] = true
	elif w.get("nodes", null) is Array:
		for raw_n in w["nodes"] as Array:
			if not (raw_n is Dictionary):
				continue
			for raw_m in Array((raw_n as Dictionary).get("mods", [])):
				if raw_m is Dictionary:
					for sc in Array((raw_m as Dictionary).get("scope", [])):
						var sc_s: String = str(sc).strip_edges()
						if sc_s != "":
							scopes[sc_s] = true
	var prof := {
		"category": str(w.get("category", "")),
		"theme_stats": tstats,
		"theme_count": maxi(1, tstats.size()),
		"req_elems": req_elems,
		"scopes": scopes,
	}
	_cache_mutex.lock()
	var pdict: Dictionary = cat.get("affinity_profiles", {}) as Dictionary
	pdict[wid] = prof
	cat["affinity_profiles"] = pdict
	_cache_mutex.unlock()
	return prof


static func _add_w(dict: Dictionary, key: String, amount: float) -> void:
	if key == "" or amount == 0.0:
		return
	dict[key] = float(dict.get(key, 0.0)) + amount


## Extracts live enabled build signals from [param c] across slotted techniques/arts, equipped gear,
## allocated Cluster Masteries, allocated Đạo Đồ keystones/notables, companions/swarms, formations, and skills.
static func _extract_build_signals(c: Character, gd: GameData, db: WorldDB = null) -> Dictionary:
	var stat_w: Dictionary = {}
	var scope_w: Dictionary = {}
	var cat_w: Dictionary = {}
	var elem_w: Dictionary = {}
	var tag_w: Dictionary = {}
	if c == null or gd == null:
		return {"stats": stat_w, "scopes": scope_w, "categories": cat_w, "elems": elem_w, "tags": tag_w}
	var arts_lib: Dictionary = {}
	if gd.registry != null and gd.registry.has_file("combat_library"):
		arts_lib = Dictionary(gd.file("combat_library").get("arts", {}))
	# 1. Slotted Công Pháp active art tags, elements & passive bonuses
	for tech_key in CongPhap.slotted(c):
		var tk: String = str(tech_key)
		if not c.techniques.has(tk):
			continue
		var entry_v: Variant = c.techniques[tk]
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var layer: int = maxi(1, int(entry.get("layer", 1)))
		var def: Dictionary = Dictionary(entry.get("def", {}))
		var tkind: String = str(def.get("tech_kind", "main"))
		if tkind == "body":
			_add_w(cat_w, "defense", 1.5)
			_add_w(cat_w, "life", 1.0)
			_add_w(stat_w, "khi_huyet_pct", 1.5)
			_add_w(stat_w, "can_cot", 1.0)
		for raw_el in Array(def.get("names", [])):
			var el_s: String = str(raw_el)
			_add_w(elem_w, el_s, 1.8)
			_add_w(scope_w, el_s, 1.2)
			_add_w(tag_w, el_s, 1.5)
		for raw_b in Array(def.get("bonuses", [])):
			if raw_b is Dictionary:
				_add_w(stat_w, str((raw_b as Dictionary).get("stat", "")), 1.4)
		for raw_ab in Array(def.get("abilities", [])):
			if not (raw_ab is Dictionary):
				continue
			var ab: Dictionary = raw_ab as Dictionary
			if int(ab.get("unlock_layer", 1)) > layer:
				continue
			var aid: String = str(ab.get("ability_id", ""))
			if aid != "" and arts_lib.has(aid) and arts_lib[aid] is Dictionary:
				var adef: Dictionary = arts_lib[aid] as Dictionary
				var ael: String = str(adef.get("element", ""))
				if ael != "":
					_add_w(elem_w, ael, 1.2)
					_add_w(scope_w, ael, 1.5)
					_add_w(tag_w, ael, 1.2)
				for raw_t in Array(adef.get("tags", [])):
					var ts: String = str(raw_t)
					_add_w(scope_w, ts, 2.0)
					_add_w(tag_w, ts, 1.8)
					if _ART_TAG_CATEGORIES.has(ts):
						_add_w(cat_w, str(_ART_TAG_CATEGORIES[ts]), 1.2)
	# 2. Controlled weapon & gear tags, affixes, and item arts (excludes overflow gear beyond control capacity)
	if db != null and not c.equipped.is_empty():
		var eval_tree: DaoDoTree = null
		if (
			(not c.tree_nodes.is_empty() or not c.dao_do_masteries.is_empty())
			and gd.registry != null
			and gd.registry.has_file(DaoDoTree.MAP_FILE)
		):
			eval_tree = DaoDoTree.load_map(gd)
		var eval_sheet: StatSheet = StatSheet.build_numeric(c, gd, db, eval_tree)
		var ctrl: Dictionary = (
			eval_sheet.cached_control() as Dictionary
			if eval_sheet.has_valid_cached_control(c)
			else CombatPower.controlled(c, gd, db, eval_sheet)
		)
		for raw_iid in Array(ctrl.get("used", [])):
			var item: Dictionary = db.get_record("items", str(raw_iid))
			if item.is_empty() or item.get("destroyed_year", null) != null:
				continue
			var base_id: String = str(item.get("base", ""))
			if base_id != "" and _ITEM_BASE_SIGNALS.has(base_id):
				var sig: Array = _ITEM_BASE_SIGNALS[base_id] as Array
				_add_w(scope_w, str(sig[0]), 2.0)
				_add_w(tag_w, str(sig[0]), 1.6)
				_add_w(cat_w, str(sig[1]), 1.6)
			var iel: String = str(item.get("element", ""))
			if iel != "":
				_add_w(elem_w, iel, 1.0)
				_add_w(scope_w, iel, 0.8)
			var fam: String = str(item.get("family", ""))
			if fam != "":
				_add_w(tag_w, fam, 1.2)
				if _ART_TAG_CATEGORIES.has(fam):
					_add_w(cat_w, str(_ART_TAG_CATEGORIES[fam]), 1.0)
			for raw_a in Array(item.get("affixes", [])):
				if raw_a is Dictionary:
					_add_w(stat_w, str((raw_a as Dictionary).get("stat", "")), 1.0)
			for raw_m in Array(item.get("modifiers", [])):
				if raw_m is Dictionary:
					_add_w(stat_w, str((raw_m as Dictionary).get("key", "")), 1.0)
			for raw_aid in Array(item.get("arts", [])):
				var aid_s: String = str(raw_aid)
				if aid_s != "" and arts_lib.has(aid_s) and arts_lib[aid_s] is Dictionary:
					for raw_t in Array((arts_lib[aid_s] as Dictionary).get("tags", [])):
						var ts: String = str(raw_t)
						_add_w(scope_w, ts, 1.5)
						_add_w(tag_w, ts, 1.2)
						if _ART_TAG_CATEGORIES.has(ts):
							_add_w(cat_w, str(_ART_TAG_CATEGORIES[ts]), 0.9)
	# 3. Allocated Cluster Masteries
	if not c.dao_do_masteries.is_empty() and gd.registry != null and gd.registry.has_file(DaoDoMastery.DATA_FILE):
		for raw_ck in c.dao_do_masteries.keys():
			var mid: String = str(c.dao_do_masteries[raw_ck])
			var opt: Dictionary = DaoDoMastery.option(gd, mid)
			if opt.is_empty():
				continue
			var gid: String = str(opt.get("group_id", ""))
			if gid != "" and _MASTERY_GROUP_SIGNALS.has(gid):
				var msig: Dictionary = _MASTERY_GROUP_SIGNALS[gid] as Dictionary
				_add_w(cat_w, str(msig.get("cat", "")), 2.5)
				for mst in Array(msig.get("stats", [])):
					_add_w(stat_w, str(mst), 1.8)
				for msc in Array(msig.get("scopes", [])):
					_add_w(scope_w, str(msc), 1.8)
					_add_w(tag_w, str(msc), 1.4)
			for raw_m in Array(opt.get("mods", [])):
				if raw_m is Dictionary:
					var md: Dictionary = raw_m as Dictionary
					_add_w(stat_w, str(md.get("stat", "")), 2.2)
					for msc in Array(md.get("scope", [])):
						_add_w(scope_w, str(msc), 2.0)
	# 4. Allocated Đạo Đồ keystones, notables & enabled effects
	if not c.tree_nodes.is_empty() and gd.registry != null and gd.registry.has_file(DaoDoTree.MAP_FILE):
		var tree: DaoDoTree = DaoDoTree.load_map(gd)
		for raw_nid in c.tree_nodes:
			var nd: Dictionary = tree.node(int(raw_nid))
			if nd.is_empty():
				continue
			var kind: String = str(nd.get("kind", ""))
			var w_mult: float = 2.8 if kind == "keystone" else (0.9 if kind == "notable" else 0.0)
			if w_mult <= 0.0:
				continue
			for raw_m in Array(nd.get("mods", [])):
				if raw_m is Dictionary:
					var md: Dictionary = raw_m as Dictionary
					_add_w(stat_w, str(md.get("stat", "")), w_mult)
					for sc in Array(md.get("scope", [])):
						_add_w(scope_w, str(sc), w_mult * 1.1)
						if _ART_TAG_CATEGORIES.has(str(sc)):
							_add_w(cat_w, str(_ART_TAG_CATEGORIES[str(sc)]), w_mult * 0.5)
			var eff_s: String = str(nd.get("effect", ""))
			if eff_s != "":
				var eff_base: String = eff_s.split(" (")[0]
				if eff_base == DaoDoTree.EFFECT_ALCHEMISTS_HEART or eff_base == DaoDoTree.EFFECT_SPIRIT_GARDEN:
					_add_w(cat_w, "craft", 2.0)
					_add_w(cat_w, "life", 1.5)
				elif eff_base == DaoDoTree.EFFECT_BURNING_LIFESPAN:
					_add_w(cat_w, "life", 2.0)
				elif eff_base == DaoDoTree.EFFECT_EARTH_VEIN_TAP:
					_add_w(cat_w, "craft", 1.5)
					_add_w(elem_w, "tho", 1.5)
	# 5. Effective deployed companions (active loyal living Spirit Beasts & deployed non-dormant Insect Swarms)
	var effective_beasts_count: int = 0
	if db != null and not c.beasts.is_empty():
		var seen_bids: Dictionary = {}
		for raw_bid in c.beasts:
			var bid: String = str(raw_bid)
			if bid == "" or seen_bids.has(bid):
				continue
			seen_bids[bid] = true
			var brec: Dictionary = db.peek_record("people", bid)
			if brec.is_empty() or not bool(brec.get("alive", false)) or str(brec.get("owner_id", "")) != c.id:
				continue
			if not bool(brec.get("active_in_combat", true)):
				continue
			var min_loy: int = CompanionRules.loyalty_min_for(gd, c.realm_index, brec)
			if int(brec.get("loyalty", 0)) < min_loy:
				continue
			effective_beasts_count += 1
	if effective_beasts_count > 0:
		_add_w(cat_w, "companion", 4.5)
		_add_w(scope_w, "beast", 4.0)
		_add_w(scope_w, "creature", 2.5)
		_add_w(tag_w, "companion", 3.0)
		_add_w(stat_w, "companion_power_pct", 3.0)
		_add_w(stat_w, "companion_health_pct", 2.0)
		_add_w(stat_w, "taming_chance", 1.5)
	var deployed_swarms_count: int = 0
	if not c.insect_colonies.is_empty():
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			if (
				str(col.get("mode", "maintain")) != "dormant"
				and int(col.get("deploy_count", 0)) > 0
				and int(col.get("count", 0)) > 0
			):
				deployed_swarms_count += 1
	if deployed_swarms_count > 0:
		_add_w(cat_w, "companion", 4.5)
		_add_w(scope_w, "creature", 3.5)
		_add_w(scope_w, "poison", 2.0)
		_add_w(tag_w, "companion", 3.0)
		_add_w(tag_w, "poison", 2.0)
		_add_w(stat_w, "companion_speed_pct", 2.5)
		_add_w(stat_w, "companion_power_pct", 2.5)
	# 6. Active Formations & Craft Skills
	if not c.formations.is_empty():
		_add_w(cat_w, "craft", 2.8)
		_add_w(stat_w, "formation_power_pct", 2.8)
		_add_w(scope_w, "formation", 2.2)
	if c.skill_level("dan_dao") >= 2:
		_add_w(cat_w, "craft", 1.8)
		_add_w(stat_w, "alchemy_success", 2.2)
		_add_w(stat_w, "pill_effect_pct", 1.6)
	if c.skill_level("luyen_khi") >= 2:
		_add_w(cat_w, "craft", 1.8)
		_add_w(stat_w, "refining_success", 2.2)
		_add_w(stat_w, "refine_grade_chance", 2.0)
		_add_w(stat_w, "artifact_power_pct", 1.5)
	if c.skill_level("phu_luc") >= 2:
		_add_w(cat_w, "craft", 1.8)
		_add_w(stat_w, "talisman_power_pct", 2.5)
		_add_w(stat_w, "talisman_success", 1.5)
		_add_w(scope_w, "seal", 2.2)
	if c.skill_level("tran_phap") >= 2:
		_add_w(cat_w, "craft", 1.8)
		_add_w(stat_w, "formation_power_pct", 2.2)
		_add_w(scope_w, "formation", 2.0)
	return {"stats": stat_w, "scopes": scope_w, "categories": cat_w, "elems": elem_w, "tags": tag_w}


static func _score_way_with_signals(
	cat: Dictionary,
	wid: String,
	signals: Dictionary,
	preferred_tag_ways: Dictionary,
	focus_category: String = "",
	focus_weight: float = DEFAULT_FOCUS_CATEGORY_WEIGHT
) -> float:
	var prof: Dictionary = _way_affinity_profile(cat, wid)
	if prof.is_empty():
		return 0.0
	var score: float = 0.0
	var stat_w: Dictionary = signals["stats"] as Dictionary
	var scope_w: Dictionary = signals["scopes"] as Dictionary
	var cat_w: Dictionary = signals["categories"] as Dictionary
	var elem_w: Dictionary = signals["elems"] as Dictionary
	var w_cat: String = str(prof["category"])
	# Theme stat overlap (normalized by sqrt(theme_count) so specialized Ways compete fairly with generalists)
	var stat_sum: float = 0.0
	var tstats: Dictionary = prof["theme_stats"] as Dictionary
	for st in stat_w.keys():
		if tstats.has(st):
			stat_sum += float(stat_w[st])
	if stat_sum > 0.0:
		score += stat_sum * 1.4 / sqrt(float(int(prof["theme_count"])))
	# Scoped combat/mechanic tag overlap (sharpest build-identity match across all 301 Ways)
	var wscopes: Dictionary = prof["scopes"] as Dictionary
	for sc in scope_w.keys():
		if wscopes.has(sc):
			score += float(scope_w[sc]) * 2.4
	# Category match
	if w_cat != "" and cat_w.has(w_cat):
		score += float(cat_w[w_cat]) * 1.9
	# Element / Way-ID match against active slotted manuals & equipped gear
	var req_elems: Dictionary = prof["req_elems"] as Dictionary
	for ek in elem_w.keys():
		if req_elems.has(ek) or wid == str(ek):
			score += float(elem_w[ek]) * 1.6
	# Curated tag boost (gentle boost, never an exclusive allowlist)
	if preferred_tag_ways.has(wid):
		score += float(preferred_tag_ways[wid])
	# Optional Sect-Stele / focus_category attunement hook (`Council P1-5`, `Codex GP10`)
	var fcat: String = focus_category.strip_edges()
	if fcat != "" and w_cat == fcat and focus_weight > 0.0:
		score += focus_weight
	return score


## Dynamically scores one Way [param way_id] against [param c]'s live enabled build signals across all 301 Ways
## (`Council P1-5`, `Codex GP10`), optionally adding [param focus_weight] when matching [param focus_category].
static func score_way_affinity(
	c: Character,
	gd: GameData,
	way_id: String,
	db: WorldDB = null,
	focus_category: String = "",
	focus_weight: float = DEFAULT_FOCUS_CATEGORY_WEIGHT
) -> float:
	if c == null or gd == null or way_id == "":
		return 0.0
	var cat: Dictionary = catalog(gd)
	var signals: Dictionary = _extract_build_signals(c, gd, db)
	var pref_tag_ways: Dictionary = {}
	var tag_w: Dictionary = signals["tags"] as Dictionary
	for tk in tag_w.keys():
		if _AFFINITY_TAG_WAYS.has(tk):
			for raw_wid in _AFFINITY_TAG_WAYS[tk] as Array:
				var ws: String = str(raw_wid)
				pref_tag_ways[ws] = maxf(float(pref_tag_ways.get(ws, 0.0)), 1.8)
	return _score_way_with_signals(cat, way_id, signals, pref_tag_ways, focus_category, focus_weight)


## Scores every eligible Way in [param pool] dynamically against [param c]'s live build signals across all 301 Ways
## (`Council P1-5`, `Codex GP10`), returning positively-scored Way IDs sorted descending by score (canonical ID tie-break).
static func ranked_dynamic_affinity_ways(
	c: Character,
	gd: GameData,
	pool: Array,
	db: WorldDB = null,
	focus_category: String = "",
	focus_weight: float = DEFAULT_FOCUS_CATEGORY_WEIGHT
) -> Array:
	if c == null or gd == null or pool.is_empty():
		return []
	var cat: Dictionary = catalog(gd)
	var signals: Dictionary = _extract_build_signals(c, gd, db)
	var pref_tag_ways: Dictionary = {}
	var tag_w: Dictionary = signals["tags"] as Dictionary
	for tk in tag_w.keys():
		if _AFFINITY_TAG_WAYS.has(tk):
			for raw_wid in _AFFINITY_TAG_WAYS[tk] as Array:
				var ws: String = str(raw_wid)
				pref_tag_ways[ws] = maxf(float(pref_tag_ways.get(ws, 0.0)), 1.8)
	var scored: Array = []
	for raw_wid in pool:
		var wid: String = str(raw_wid)
		var sc: float = _score_way_with_signals(cat, wid, signals, pref_tag_ways, focus_category, focus_weight)
		if sc > 1e-6:
			scored.append([int(round(sc * 10000.0)), sc, wid])
	scored.sort_custom(
		func(a: Array, b: Array) -> bool:
			var qa: int = int(a[0])
			var qb: int = int(b[0])
			if qa != qb:
				return qa > qb
			return str(a[2]) < str(b[2])
	)
	var out: Array = []
	for item in scored:
		out.append(str((item as Array)[2]))
	return out


## Returns the top-band dynamic affinity candidates for Slot 1 (up to `_DYNAMIC_AFFINITY_TOP_BAND`,
## keeping Ways near the top score so draws stay tightly build-aligned while preserving seed variety).
static func _dynamic_slot1_candidates(
	c: Character,
	gd: GameData,
	pool: Array,
	db: WorldDB = null,
	focus_category: String = "",
	focus_weight: float = DEFAULT_FOCUS_CATEGORY_WEIGHT
) -> Array:
	if c == null or gd == null or pool.is_empty():
		return []
	var cat: Dictionary = catalog(gd)
	var signals: Dictionary = _extract_build_signals(c, gd, db)
	var pref_tag_ways: Dictionary = {}
	var tag_w: Dictionary = signals["tags"] as Dictionary
	for tk in tag_w.keys():
		if _AFFINITY_TAG_WAYS.has(tk):
			for raw_wid in _AFFINITY_TAG_WAYS[tk] as Array:
				var ws: String = str(raw_wid)
				pref_tag_ways[ws] = maxf(float(pref_tag_ways.get(ws, 0.0)), 1.8)
	var scored: Array = []
	for raw_wid in pool:
		var wid: String = str(raw_wid)
		var sc: float = _score_way_with_signals(cat, wid, signals, pref_tag_ways, focus_category, focus_weight)
		if sc > 1e-6:
			scored.append([int(round(sc * 10000.0)), sc, wid])
	if scored.is_empty():
		return []
	scored.sort_custom(
		func(a: Array, b: Array) -> bool:
			var qa: int = int(a[0])
			var qb: int = int(b[0])
			if qa != qb:
				return qa > qb
			return str(a[2]) < str(b[2])
	)
	var top_score: float = float((scored[0] as Array)[1])
	var floor_score: float = top_score * 0.60
	var out: Array = []
	for i in mini(scored.size(), _DYNAMIC_AFFINITY_TOP_BAND):
		var pair: Array = scored[i] as Array
		if out.size() >= 4 and float(pair[1]) < floor_score:
			break
		out.append(str(pair[2]))
	return out


## Slot 2 affinity pool: eligible Ways matching [param c]'s Spiritual Roots (`linh_can`) and
## slotted manual elements/art tags (`Council P1-5` Slot 2: root & slotted-manual potential).
static func root_manual_affinity_ways(c: Character, gd: GameData, pool: Array) -> Array:
	if c == null or gd == null or pool.is_empty():
		return []
	var tags: Dictionary = {}
	var elems: Dictionary = {}
	# 1. Active Công Pháp elements and art tags
	var arts_lib: Dictionary = {}
	if gd.registry != null and gd.registry.has_file("combat_library"):
		arts_lib = Dictionary(gd.file("combat_library").get("arts", {}))
	for tech_key in CongPhap.slotted(c):
		var tk: String = str(tech_key)
		if not c.techniques.has(tk):
			continue
		var entry: Variant = c.techniques[tk]
		if not (entry is Dictionary):
			continue
		var def: Dictionary = Dictionary((entry as Dictionary).get("def", {}))
		for raw_el in Array(def.get("names", [])):
			var el_s: String = str(raw_el)
			if el_s != "":
				elems[el_s] = true
				tags[el_s] = true
		for raw_ab in Array(def.get("abilities", [])):
			if raw_ab is Dictionary:
				var aid: String = str((raw_ab as Dictionary).get("ability_id", ""))
				if aid != "" and arts_lib.has(aid) and arts_lib[aid] is Dictionary:
					var adef: Dictionary = arts_lib[aid] as Dictionary
					var ael: String = str(adef.get("element", ""))
					if ael != "":
						tags[ael] = true
					for t in Array(adef.get("tags", [])):
						tags[str(t)] = true
	# 2. Strongest Linh Căn elements & variants
	if c.linh_can != null:
		for raw_el in c.linh_can.elements.keys():
			var ek: String = str(raw_el)
			if c.linh_can.purity(ek) >= 35.0:
				elems[ek] = true
				tags[ek] = true
		for raw_vk in c.linh_can.variants.keys():
			var vk: String = str(raw_vk)
			if c.linh_can.purity(vk) >= 30.0:
				elems[vk] = true
				tags[vk] = true
	# 3. Collect candidate Ways from tag map + Way req matching
	var preferred_set: Dictionary = {}
	for tk in tags.keys():
		if _AFFINITY_TAG_WAYS.has(tk):
			for raw_wid in _AFFINITY_TAG_WAYS[tk] as Array:
				preferred_set[str(raw_wid)] = true
	var out: Array = []
	for raw_wid in pool:
		var wid: String = str(raw_wid)
		if preferred_set.has(wid):
			out.append(wid)
			continue
		var w: Dictionary = way(gd, wid)
		var req_v: Variant = w.get("req", null)
		if req_v is Dictionary and not (req_v as Dictionary).is_empty():
			var req_d: Dictionary = req_v as Dictionary
			var matched: bool = false
			for grp in ["elements", "elements_any", "variants", "variant"]:
				var gv: Variant = req_d.get(grp, null)
				if gv is Dictionary:
					for rk in (gv as Dictionary).keys():
						if elems.has(str(rk)):
							matched = true
							break
				if matched:
					break
			if matched:
				out.append(wid)
	return out


## Returns combined eligible build-affinity Ways from [param pool] for [param c] (union of
## Slot-1 dynamic 301-Way live-build top band and Slot-2 spiritual-root/slotted-manual affinity Ways;
## `MP-16`, `Council P1-5`, `Codex GP10`).
static func affinity_ways(
	c: Character, gd: GameData, pool: Array, db: WorldDB = null, focus_category: String = ""
) -> Array:
	if c == null or gd == null or pool.is_empty():
		return []
	var seen: Dictionary = {}
	var out: Array = []
	for raw_wid in _dynamic_slot1_candidates(c, gd, pool, db, focus_category):
		var ws: String = str(raw_wid)
		if not seen.has(ws):
			seen[ws] = true
			out.append(ws)
	for raw_wid in root_manual_affinity_ways(c, gd, pool):
		var ws: String = str(raw_wid)
		if not seen.has(ws):
			seen[ws] = true
			out.append(ws)
	return out


## Returns eligible Sect Signature Ways from [param pool] for [param c]'s sect (`MP-16`).
static func sect_signature_ways(c: Character, gd: GameData, pool: Array, db: WorldDB = null) -> Array:
	if c == null or gd == null or pool.is_empty():
		return []
	var elig_set: Dictionary = {}
	for raw_wid in pool:
		elig_set[str(raw_wid)] = true
	var skey: String = ""
	if c.sect_id != "":
		if db != null:
			var srec: Dictionary = db.get_record("sects", c.sect_id)
			if not srec.is_empty():
				skey = str(srec.get("key", ""))
		if skey == "" and SECT_SIGNATURE_WAYS.has(c.sect_id):
			skey = c.sect_id
	var cands: Array = []
	if skey != "" and SECT_SIGNATURE_WAYS.has(skey):
		for raw_wid in SECT_SIGNATURE_WAYS[skey] as Array:
			var ws: String = str(raw_wid)
			if elig_set.has(ws) and not cands.has(ws):
				cands.append(ws)
	elif c.sect_id != "":
		# Generic / generated sect fallback: orthodox sect disciplines
		for ws in ["tran_array", "kiem", "dan", "su", "hieu", "tam"]:
			if elig_set.has(ws) and not cands.has(ws):
				cands.append(ws)
	else:
		# Rogue / clan cultivator signature discovery Ways
		for ws in ["tieu_dao", "an_dat", "ky_craft", "thau", "hong_tran"]:
			if elig_set.has(ws) and not cands.has(ws):
				cands.append(ws)
	return cands


static func _keyed_shuffle(arr: Array, hash_key: String) -> Array:
	var out: Array = arr.duplicate()
	if out.size() <= 1:
		return out
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash(hash_key)
	for i in out.size() - 1:
		var j: int = i + r.randi_range(0, out.size() - 1 - i)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


static func _draw_affinity_slotted_offer(
	c: Character,
	gd: GameData,
	work_pool: Array,
	k: int,
	game_seed_str: String,
	slot_k: String,
	db: WorldDB = null,
	focus_category: String = ""
) -> Array:
	# Affinity-slotted glimpse offer (`MP-16`, `Council P1-5`, `Codex GP10`):
	#   Slot 1: Dynamic 301-Way live-build match (with optional `focus_category` attunement bias)
	#   Slot 2: Spiritual roots & slotted-manual potential
	#   Slot 3: Sect signature Way
	#   Slots 4..k: Deterministic wild-card discovery
	var offer_aff: Array = []
	var picked: Dictionary = {}
	var fcat: String = focus_category.strip_edges()
	var dyn_pool: Array = _dynamic_slot1_candidates(c, gd, work_pool, db, fcat)
	var root_pool: Array = root_manual_affinity_ways(c, gd, work_pool)
	# Slot 1: Dynamic 301-Way live-build match (falls back to root/manual pool if build signals are empty)
	if offer_aff.size() < k:
		var slot1_src: Array = dyn_pool if not dyn_pool.is_empty() else root_pool
		var slot1_key: String = (
			"dao_offer_dyn:%s:%s:%s:%s" % [game_seed_str, c.id, slot_k, fcat]
			if fcat != ""
			else "dao_offer_dyn:%s:%s:%s" % [game_seed_str, c.id, slot_k]
		)
		for raw_wid in _keyed_shuffle(slot1_src, slot1_key):
			var ws: String = str(raw_wid)
			if not picked.has(ws):
				picked[ws] = true
				offer_aff.append(ws)
				break
	# Slot 2: Spiritual roots & slotted-manual potential (falls back to dynamic pool if root pool exhausted)
	if offer_aff.size() < k:
		var slot2_src: Array = root_pool if not root_pool.is_empty() else dyn_pool
		for raw_wid in _keyed_shuffle(slot2_src, "dao_offer_aff:%s:%s:%s" % [game_seed_str, c.id, slot_k]):
			var ws: String = str(raw_wid)
			if not picked.has(ws):
				picked[ws] = true
				offer_aff.append(ws)
				break
	# Fallback to dynamic pool if Slot 2 was skipped because root_pool only held Slot 1's pick
	if offer_aff.size() < mini(2, k) and not dyn_pool.is_empty():
		for raw_wid in _keyed_shuffle(dyn_pool, "dao_offer_dyn2:%s:%s:%s" % [game_seed_str, c.id, slot_k]):
			var ws: String = str(raw_wid)
			if not picked.has(ws):
				picked[ws] = true
				offer_aff.append(ws)
				break
	# Slot 3: Sect signature Way
	if offer_aff.size() < k:
		var sect_cands: Array = _keyed_shuffle(
			sect_signature_ways(c, gd, work_pool, db),
			"dao_offer_sect:%s:%s:%s" % [game_seed_str, c.id, slot_k]
		)
		for raw_wid in sect_cands:
			var ws: String = str(raw_wid)
			if not picked.has(ws):
				picked[ws] = true
				offer_aff.append(ws)
				break
	# Slots 4..k: Deterministic wild-card discovery over remaining pool
	var need_wild: int = k - offer_aff.size()
	if need_wild > 0:
		var wild_pool: Array = []
		for raw_wid in work_pool:
			var ws: String = str(raw_wid)
			if not picked.has(ws):
				wild_pool.append(ws)
		var wild_rng := RandomNumberGenerator.new()
		wild_rng.seed = RngUtils.stable_hash("dao_offer:%s:%s:%s" % [game_seed_str, c.id, slot_k])
		var draw_n: int = mini(need_wild, wild_pool.size())
		for i in draw_n:
			var j: int = i + wild_rng.randi_range(0, wild_pool.size() - 1 - i)
			var tmp: Variant = wild_pool[i]
			wild_pool[i] = wild_pool[j]
			wild_pool[j] = tmp
			offer_aff.append(wild_pool[i])
	return offer_aff


## Performs exact `k = min(dao_offer_size + offer_bonus, |E|)` deterministic keyed draws over [method eligible_ways]
## (`0` draws on `session.rng`). Standard cultivation glimpses (`preferred_ways` empty & `preferred_category == ""`)
## use affinity-slotted offers (`MP-16`, `Council P1-5`: Slot 1 dynamic 301-Way live build, Slot 2 roots/manual,
## Slot 3 sect signature, remainder wild-card discovery; optional [param focus_category] applies a gentle
## Sect-Stele attunement weight bias without hard-locking slots).
static func roll_glimpse_offer(
	c: Character,
	gd: GameData,
	game_seed_str: String,
	offer_bonus: int = 0,
	preferred_ways: Variant = [],
	preferred_category: String = "",
	slot_key_override: String = "",
	db: WorldDB = null,
	focus_category: String = ""
) -> Array:
	if c == null or gd == null:
		return []
	var pool: Array = eligible_ways(c, gd)
	if pool.is_empty():
		return []
	var innate_bonus: int = 1 if held_effects(c, gd).has(INNATE_UNDERSTANDING_EFFECT) else 0
	var sz: int = maxi(1, offer_size(gd) + maxi(0, offer_bonus) + innate_bonus)
	var k: int = mini(sz, pool.size())
	var eff_slot_override: String = slot_key_override.strip_edges()
	var raw_pref_ways: Array = []
	if preferred_ways is Array:
		raw_pref_ways = preferred_ways as Array
	elif preferred_ways is PackedStringArray:
		for pw in preferred_ways as PackedStringArray:
			raw_pref_ways.append(pw)
	elif preferred_ways is String:
		var pws_arg: String = (preferred_ways as String).strip_edges()
		if pws_arg != "":
			if eff_slot_override == "" and (pws_arg == AVATAR_GLIMPSE_KEY or pws_arg.is_valid_int()):
				eff_slot_override = pws_arg
			elif not way(gd, pws_arg).is_empty():
				raw_pref_ways.append(pws_arg)
			elif eff_slot_override == "":
				eff_slot_override = pws_arg
	var clean_pref_ways: Array = []
	for raw_pw in raw_pref_ways:
		var pws: String = str(raw_pw).strip_edges()
		if pws != "" and not clean_pref_ways.has(pws):
			clean_pref_ways.append(pws)
	var pref_cat: String = preferred_category.strip_edges()
	var slot_k: String = eff_slot_override if eff_slot_override != "" else glimpse_slot_key(c, gd)
	if slot_k == "":
		slot_k = str(c.realm_index)
	if clean_pref_ways.is_empty() and pref_cat == "":
		return _draw_affinity_slotted_offer(c, gd, pool, k, game_seed_str, slot_k, db, focus_category)
	# Themed path: pin eligible preferred Ways (authored order) + keyed-shuffled category Ways to front.
	var elig_set: Dictionary = {}
	for raw_wid in pool:
		elig_set[str(raw_wid)] = true
	var pinned: Array = []
	var used_set: Dictionary = {}
	for pw_id in clean_pref_ways:
		var wid_p: String = str(pw_id)
		if elig_set.has(wid_p) and not used_set.has(wid_p):
			pinned.append(wid_p)
			used_set[wid_p] = true
	if pref_cat != "":
		var cat_pool: Array = []
		for raw_wid in pool:
			var wid_c: String = str(raw_wid)
			if used_set.has(wid_c):
				continue
			if str(way(gd, wid_c).get("category", "")) == pref_cat:
				cat_pool.append(wid_c)
		if cat_pool.size() > 1:
			var cat_rng := RandomNumberGenerator.new()
			cat_rng.seed = RngUtils.stable_hash(
				"dao_offer_themed:%s:%s:%s:%s" % [game_seed_str, c.id, slot_k, pref_cat]
			)
			for i in cat_pool.size():
				var j: int = i + cat_rng.randi_range(0, cat_pool.size() - 1 - i)
				var tmp_c: Variant = cat_pool[i]
				cat_pool[i] = cat_pool[j]
				cat_pool[j] = tmp_c
		for wid_c in cat_pool:
			pinned.append(wid_c)
			used_set[wid_c] = true
	var offer: Array = pinned.slice(0, mini(k, pinned.size()))
	var rem_need: int = k - offer.size()
	if rem_need > 0:
		var rem_pool: Array = []
		for raw_wid in pool:
			var wid_r: String = str(raw_wid)
			if not used_set.has(wid_r):
				rem_pool.append(wid_r)
		var fill_k: int = mini(rem_need, rem_pool.size())
		var fill_rng := RandomNumberGenerator.new()
		var theme_tag: String = pref_cat if pref_cat != "" else ",".join(PackedStringArray(clean_pref_ways))
		fill_rng.seed = RngUtils.stable_hash(
			"dao_offer_themed:%s:%s:%s:%s:fill" % [game_seed_str, c.id, slot_k, theme_tag]
		)
		for i in fill_k:
			var j: int = i + fill_rng.randi_range(0, rem_pool.size() - 1 - i)
			var tmp_r: Variant = rem_pool[i]
			rem_pool[i] = rem_pool[j]
			rem_pool[j] = tmp_r
		for i in fill_k:
			offer.append(rem_pool[i])
	return offer


## Rolls a fresh affinity-slotted glimpse offer for the `1×` glimpse reroll (`MP-16`, `Council P1-5`), excluding
## previously offered Ways in [param exclude_ways] whenever enough other eligible Ways exist (`0` session.rng draws).
static func reroll_glimpse_offer(
	c: Character,
	gd: GameData,
	game_seed_str: String,
	slot_key: String,
	exclude_ways: Array = [],
	offer_bonus: int = 0,
	reroll_index: int = 1,
	db: WorldDB = null,
	focus_category: String = ""
) -> Array:
	if c == null or gd == null:
		return []
	var full_pool: Array = eligible_ways(c, gd)
	if full_pool.is_empty():
		return []
	var innate_bonus: int = 1 if held_effects(c, gd).has(INNATE_UNDERSTANDING_EFFECT) else 0
	var sz: int = maxi(1, offer_size(gd) + maxi(0, offer_bonus) + innate_bonus)
	var k: int = mini(sz, full_pool.size())
	var excl: Dictionary = {}
	for raw_e in exclude_ways:
		excl[str(raw_e)] = true
	var fresh_pool: Array = []
	for raw_w in full_pool:
		var ws: String = str(raw_w)
		if not excl.has(ws):
			fresh_pool.append(ws)
	var work_pool: Array = fresh_pool if fresh_pool.size() >= k else full_pool
	var reroll_slot: String = "%s:reroll:%d" % [slot_key if slot_key != "" else str(c.realm_index), maxi(1, reroll_index)]
	return _draw_affinity_slotted_offer(c, gd, work_pool, k, game_seed_str, reroll_slot, db, focus_category)


## Returns all capstones currently held by [param c] across all unlocked Ways: `{by_ref: {"way:id" -> info}, by_effect: {"Effect Name" -> info}}`.
static func held_capstones(c: Character, gd: GameData) -> Dictionary:
	var by_ref: Dictionary = {}
	var by_eff: Dictionary = {}
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return {"by_ref": by_ref, "by_effect": by_eff}
	for raw_wid in c.way_nodes_open.keys():
		var wid: String = str(raw_wid)
		var w: Dictionary = way(gd, wid)
		if w.is_empty():
			continue
		var wname: String = str(w.get("name", wid))
		var arr_v: Variant = c.way_nodes_open.get(raw_wid, null)
		if not (arr_v is Array):
			continue
		for raw_nid in arr_v as Array:
			var nid: int = int(raw_nid)
			var nd: Dictionary = node(gd, wid, nid)
			if nd.is_empty() or str(nd.get("kind", "")) != "capstone":
				continue
			var ref_s: String = "%s:%d" % [wid, nid]
			var eff_s: String = str(nd.get("effect", ""))
			var info := {
				"ref": ref_s,
				"way_id": wid,
				"way_name": wname,
				"node_id": nid,
				"node_name": str(nd.get("name", "#%d" % nid)),
				"effect": eff_s,
				"rivals": Array(nd.get("rivals", []))
			}
			by_ref[ref_s] = info
			if eff_s != "":
				by_eff[eff_s] = info
	return {"by_ref": by_ref, "by_effect": by_eff}


## Returns all held `minor` Way Effects mapped to the first Way that granted each: `effect_name -> {way_id, way_name, node_id, node_name}`.
static func held_shared_minors(c: Character, gd: GameData) -> Dictionary:
	var out: Dictionary = {}
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return out
	var order: Array = []
	for wid in c.ways_unlocked:
		order.append(str(wid))
	for raw_wid in c.way_nodes_open.keys():
		var ws: String = str(raw_wid)
		if not order.has(ws):
			order.append(ws)
	for wid in order:
		var w: Dictionary = way(gd, wid)
		if w.is_empty():
			continue
		var wname: String = str(w.get("name", wid))
		var arr_v: Variant = c.way_nodes_open.get(wid, null)
		if not (arr_v is Array):
			continue
		for raw_nid in arr_v as Array:
			var nid: int = int(raw_nid)
			var nd: Dictionary = node(gd, wid, nid)
			if nd.is_empty():
				continue
			var eff: String = str(nd.get("effect", ""))
			if eff == "" or str(nd.get("effect_tier", "")) != "minor":
				continue
			if not out.has(eff):
				out[eff] = {
					"way_id": wid, "way_name": wname, "node_id": nid, "node_name": str(nd.get("name", "#%d" % nid))
				}
	return out


## Returns `{way_id, way_name, node_id, node_name}` if [param c] already holds minor Effect [param effect_name]
static func shared_minor_owner(
	c: Character, gd: GameData, effect_name: String, exclude_way_id: String = ""
) -> Dictionary:
	if effect_name == "" or c == null or gd == null or c.way_nodes_open.is_empty():
		return {}
	var owners: Dictionary = held_shared_minors(c, gd)
	if not owners.has(effect_name):
		return {}
	var info: Dictionary = owners[effect_name] as Dictionary
	if exclude_way_id != "" and str(info.get("way_id", "")) == exclude_way_id:
		return {}
	return info


## Returns rival conflict metadata `{ref, way_id, way_name, node_id, node_name, effect}` if buying
static func rival_conflict(c: Character, gd: GameData, way_id: String, nd: Dictionary) -> Dictionary:
	if str(nd.get("kind", "")) != "capstone":
		return {}
	var caps: Dictionary = held_capstones(c, gd)
	return _rival_conflict_with(way_id, nd, caps["by_ref"] as Dictionary, caps["by_effect"] as Dictionary)


## Finds the nearest open node ID in [param open_set] to [param target_id] via BFS, or `-1`.
static func nearest_open_node(gd: GameData, way_id: String, open_set: Dictionary, target_id: int) -> int:
	if open_set.is_empty():
		return -1
	if open_set.has(target_id):
		return target_id
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return -1
	var visited: Dictionary = {target_id: true}
	var queue: Array[int] = [target_id]
	var head: int = 0
	while head < queue.size():
		var u: int = queue[head]
		head += 1
		for v in neighbors(gd, way_id, u):
			if open_set.has(v):
				return v
			if not visited.has(v):
				visited[v] = true
				queue.append(v)
	return -1


## Computes the nearest open node ID in [param open_set] for every reachable node in [param way_id]
static func nearest_open_nodes(gd: GameData, way_id: String, open_set: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if open_set.is_empty():
		return out
	var g: Dictionary = _graph_for(gd, way_id)
	if g.is_empty():
		return out
	var open_ids: Array[int] = []
	for raw_id in open_set:
		open_ids.append(int(raw_id))
	open_ids.sort()
	if bool(g["dense"]):
		var offsets: PackedInt32Array = g["adj_offsets"] as PackedInt32Array
		var targets: PackedInt32Array = g["adj_targets"] as PackedInt32Array
		var n_count: int = offsets.size() - 1
		if n_count <= 0:
			return out
		var nearest := PackedInt32Array()
		nearest.resize(n_count)
		nearest.fill(-1)
		var queue := PackedInt32Array()
		queue.resize(n_count)
		var q_tail: int = 0
		for oid in open_ids:
			if oid >= 0 and oid < n_count and nearest[oid] == -1:
				nearest[oid] = oid
				queue[q_tail] = oid
				q_tail += 1
		var q_head: int = 0
		while q_head < q_tail:
			var u: int = queue[q_head]
			q_head += 1
			var nu: int = nearest[u]
			var s_idx: int = offsets[u]
			var e_idx: int = offsets[u + 1]
			for idx in range(s_idx, e_idx):
				var v: int = targets[idx]
				if nearest[v] == -1:
					nearest[v] = nu
					queue[q_tail] = v
					q_tail += 1
		for nid in n_count:
			if nearest[nid] != -1:
				out[nid] = nearest[nid]
		return out
	var queue_sp: Array[int] = []
	for oid in open_ids:
		if not out.has(oid):
			out[oid] = oid
			queue_sp.append(oid)
	var head_sp: int = 0
	while head_sp < queue_sp.size():
		var u_sp: int = queue_sp[head_sp]
		head_sp += 1
		var nu_sp: int = int(out[u_sp])
		for v_sp in neighbors(gd, way_id, u_sp):
			if not out.has(v_sp):
				out[v_sp] = nu_sp
				queue_sp.append(v_sp)
	return out


## Validates an ordered batch of Way node IDs all-or-nothing against unlock status, node existence,
static func validate_allocations(c: Character, gd: GameData, way_id: String, node_ids: Array) -> Dictionary:
	if c == null or gd == null:
		return {
			"ok": false,
			"reason_code": "invalid_args",
			"reason": "No character or data available.",
			"lines": ["No character or data available."]
		}
	if node_ids.is_empty():
		return {
			"ok": false,
			"reason_code": "empty_plan",
			"reason": "No Way nodes specified.",
			"lines": ["No Way nodes specified."]
		}
	if not c.ways_unlocked.has(way_id):
		var msg_u: String = "Way '%s' has not been glimpsed." % way_id
		return {"ok": false, "reason_code": "not_glimpsed", "reason": msg_u, "lines": [msg_u]}
	var w: Dictionary = way(gd, way_id)
	if w.is_empty():
		var msg_w: String = "Unknown Way '%s'." % way_id
		return {"ok": false, "reason_code": "unknown_way", "reason": msg_w, "lines": [msg_w]}
	var start_id: int = int(w.get("start_id", 0))
	var sim_open: Dictionary = _open_set_for(c, way_id, start_id)
	var caps: Dictionary = held_capstones(c, gd)
	var sim_cap_refs: Dictionary = (caps["by_ref"] as Dictionary).duplicate(true)
	var sim_cap_effs: Dictionary = (caps["by_effect"] as Dictionary).duplicate(true)
	var held_minors: Dictionary = held_shared_minors(c, gd)
	var wname: String = str(w.get("name", way_id))
	var steps: Array = []
	var clean_ids: Array = []
	for raw_nid in node_ids:
		if not DataRegistry.is_json_int(raw_nid):
			var msg_i: String = "Invalid Way node id '%s'." % str(raw_nid)
			return {"ok": false, "reason_code": "invalid_node", "reason": msg_i, "lines": [msg_i]}
		var nid: int = int(raw_nid)
		var nd: Dictionary = node(gd, way_id, nid)
		if nd.is_empty():
			var msg_m: String = "Unknown node #%d in %s." % [nid, wname]
			return {"ok": false, "reason_code": "unknown_node", "failed_node": nid, "reason": msg_m, "lines": [msg_m]}
		if sim_open.has(nid):
			var msg_o: String = "Node #%d (%s) is already open." % [nid, str(nd.get("name", "#%d" % nid))]
			return {"ok": false, "reason_code": "already_open", "failed_node": nid, "reason": msg_o, "lines": [msg_o]}
		# Adjacency check
		var adj_ok: bool = false
		for nb in neighbors(gd, way_id, nid):
			if sim_open.has(nb):
				adj_ok = true
				break
		if not adj_ok:
			var near_id: int = nearest_open_node(gd, way_id, sim_open, nid)
			var near_nd: Dictionary = node(gd, way_id, near_id) if near_id >= 0 else {}
			var near_lbl: String = str(near_nd.get("name", "#%d" % near_id)) if near_id >= 0 else "start"
			var msg_a: String = (
				"Node #%d (%s) is not adjacent to an open node (nearest bought: #%d %s)."
				% [nid, str(nd.get("name", "#%d" % nid)), near_id, near_lbl]
			)
			return {
				"ok": false,
				"reason_code": "not_adjacent",
				"failed_node": nid,
				"nearest_open_id": near_id,
				"reason": msg_a,
				"lines": [msg_a]
			}
		# Capstone rival exclusion (intra- and cross-Way)
		var kind: String = str(nd.get("kind", ""))
		if kind == "capstone":
			var rc: Dictionary = _rival_conflict_with(way_id, nd, sim_cap_refs, sim_cap_effs)
			if not rc.is_empty():
				var msg_r: String = (
					"Capstone %s is rival to %s (%s)."
					% [
						str(nd.get("name", "#%d" % nid)),
						str(rc.get("node_name", rc.get("ref", ""))),
						str(rc.get("way_name", rc.get("way_id", "")))
					]
				)
				return {
					"ok": false,
					"reason_code": "rival_locked",
					"failed_node": nid,
					"rival": rc.duplicate(true),
					"reason": msg_r,
					"lines": [msg_r]
				}
		# Shared minor deduplication (AC-DAO-23)
		var eff_s: String = str(nd.get("effect", ""))
		var eff_tier: String = str(nd.get("effect_tier", ""))
		var suppressed_eff: String = ""
		if eff_s != "" and eff_tier == "minor":
			if held_minors.has(eff_s):
				var owner_d: Dictionary = held_minors[eff_s] as Dictionary
				if str(owner_d.get("way_id", "")) != way_id:
					var mods_arr: Array = Array(nd.get("mods", []))
					if mods_arr.is_empty():
						var msg_sm: String = (
							"Shared minor Effect '%s' is already held through %s (%s)."
							% [
								eff_s,
								str(owner_d.get("way_name", owner_d.get("way_id", ""))),
								str(owner_d.get("way_id", ""))
							]
						)
						return {
							"ok": false,
							"reason_code": "duplicate_shared_minor",
							"failed_node": nid,
							"source_way_id": str(owner_d.get("way_id", "")),
							"source_way_name": str(owner_d.get("way_name", "")),
							"effect": eff_s,
							"reason": msg_sm,
							"lines": [msg_sm],
						}
					suppressed_eff = eff_s
			else:
				held_minors[eff_s] = {
					"way_id": way_id, "way_name": wname, "node_id": nid, "node_name": str(nd.get("name", "#%d" % nid))
				}
		sim_open[nid] = true
		if kind == "capstone":
			var ref_s: String = "%s:%d" % [way_id, nid]
			var cinfo := {
				"ref": ref_s,
				"way_id": way_id,
				"way_name": wname,
				"node_id": nid,
				"node_name": str(nd.get("name", "#%d" % nid)),
				"effect": eff_s,
				"rivals": Array(nd.get("rivals", []))
			}
			sim_cap_refs[ref_s] = cinfo
			if eff_s != "":
				sim_cap_effs[eff_s] = cinfo
		clean_ids.append(nid)
		steps.append(
			{
				"node_id": nid,
				"name": str(nd.get("name", "#%d" % nid)),
				"kind": kind,
				"effect": eff_s,
				"suppressed_effect": suppressed_eff
			}
		)
	var cost_per: int = node_cost(gd)
	var total_cost: int = clean_ids.size() * cost_per
	if total_cost > c.tree_points:
		var shortfall: int = total_cost - c.tree_points
		var msg_p: String = (
			"Way plan costs %d points (%d node(s) x %d); you have %d (shortfall: %d)."
			% [total_cost, clean_ids.size(), cost_per, c.tree_points, shortfall]
		)
		return {
			"ok": false,
			"reason_code": "insufficient_points",
			"cost": total_cost,
			"available": c.tree_points,
			"shortfall": shortfall,
			"reason": msg_p,
			"lines": [msg_p]
		}
	return {
		"ok": true,
		"reason_code": "",
		"reason": "",
		"way_id": way_id,
		"cost": total_cost,
		"cost_per_node": cost_per,
		"node_ids": clean_ids,
		"steps": steps,
		"permanent_note_key": NODE_PERMANENT_NOTE_KEY,
	}


## Applies [param node_ids] atomically (all-or-nothing) on [param c], deducting `dao_node_cost` (2 pts/node)
static func apply_allocations(
	c: Character, gd: GameData, db: WorldDB, way_id: String, node_ids: Array, year: int = 0, season: int = 0
) -> Dictionary:
	var v: Dictionary = validate_allocations(c, gd, way_id, node_ids)
	if not bool(v.get("ok", false)):
		return v
	var w: Dictionary = way(gd, way_id)
	var wname: String = str(w.get("name", way_id))
	var start_id: int = int(w.get("start_id", 0))
	var cost: int = int(v["cost"])
	var cost_per: int = int(v["cost_per_node"])
	var clean_ids: Array = v["node_ids"] as Array
	var steps: Array = v["steps"] as Array
	var open_arr: Array = []
	if c.way_nodes_open.has(way_id) and c.way_nodes_open[way_id] is Array:
		for raw_x in c.way_nodes_open[way_id] as Array:
			var xi: int = int(raw_x)
			if not open_arr.has(xi):
				open_arr.append(xi)
	if not open_arr.has(start_id):
		open_arr.push_front(start_id)
	c.tree_points -= cost
	for nid in clean_ids:
		open_arr.append(int(nid))
	c.way_nodes_open[way_id] = open_arr
	var new_state: String = way_state(c, gd, way_id)
	var lines: Array = []
	var capstones_bought: Array = []
	var world_events: Array = []
	var places_arr: Array = [c.location_id] if c.location_id != "" else []
	for st_v in steps:
		var sd: Dictionary = st_v as Dictionary
		var nid: int = int(sd["node_id"])
		var nname: String = str(sd["name"])
		lines.append("The Way %s: %s (#%d, -%d pts)." % [wname, nname, nid, cost_per])
		if str(sd["kind"]) == "capstone":
			capstones_bought.append(nid)
			if db != null and not _has_logged_capstone_event(db, c, way_id, nid):
				var eid: String = db.log_event(
					year,
					season,
					"dao_capstone",
					"%s comprehended %s in %s." % [c.name, nname, wname],
					[c.id],
					places_arr,
					[],
					{
						"way_id": way_id,
						"way_name": wname,
						"node_id": nid,
						"node_name": nname,
						"effect": str(sd["effect"]),
						"state": new_state,
						"text_key": "history.dao_capstone",
						"text_params": {
							"actor": c.name,
							"node_name": nname,
							"way_name": wname,
							"way_id": way_id,
							"node_id": nid,
						},
					}
				)
				world_events.append(eid)
	return {
		"ok": true,
		"reason_code": "",
		"reason": "",
		"way_id": way_id,
		"spent": cost,
		"points_left": c.tree_points,
		"state": new_state,
		"nodes_opened": clean_ids,
		"capstones_bought": capstones_bought,
		"world_events": world_events,
		"steps": steps,
		"lines": lines,
		"permanent_note_key": NODE_PERMANENT_NOTE_KEY,
	}


static func _has_logged_capstone_event(db: WorldDB, c: Character, way_id: String, node_id: int) -> bool:
	if db == null or c == null:
		return false
	var evs: Array = db.events_of(c.id) if c.id != "" else db.all("events")
	for raw_ev in evs:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if str(ev.get("type", "")) != "dao_capstone":
			continue
		var ed_v: Variant = ev.get("data", null)
		if not (ed_v is Dictionary):
			continue
		var ed: Dictionary = ed_v as Dictionary
		if str(ed.get("way_id", "")) == way_id and int(ed.get("node_id", -1)) == node_id:
			if c.id != "":
				return true
			var people_v: Variant = ev.get("people", null)
			if people_v is Array and (people_v as Array).has(c.id):
				return true
	return false


## Default multiplier applied to `DaoDoTree.respec_cost_lt` for within-Way leaf node respec (`way_respec_mult`).
const DEFAULT_WAY_RESPEC_MULT := 2


## Returns the configured multiplier for within-Way node respec (`way_respec_mult` in `dao_do_side_trees.json`, default 2).
static func respec_cost_mult(gd: GameData = null) -> int:
	var mult: int = DEFAULT_WAY_RESPEC_MULT
	if gd != null and gd.registry != null and gd.registry.has_file(SideTree.DATA_FILE):
		var raw_m: Variant = gd.file(SideTree.DATA_FILE).get("way_respec_mult", null)
		if raw_m != null and int(raw_m) > 0:
			mult = int(raw_m)
	return mult


## Returns the Linh Thạch cost to unallocate one within-Way leaf node (`way_respec_mult` × Đạo Đồ node cost; `Council P1-3`).
static func respec_cost_lt(c: Character, gd: GameData = null) -> int:
	return DaoDoTree.respec_cost_lt(c, gd) * respec_cost_mult(gd)


## Validates whether [param node_id] inside unlocked Way [param way_id] can be safely unallocated on
## [param c] without disconnecting the remaining open nodes from the Way start node (`Council P1-3`).
## Keeps the 4-5 chosen Way slots themselves permanent, and refuses unallocating *The Avatar Walks*
## once a 5th Dao slot has already been bound.
static func can_unallocate_way_node(
	c: Character, way_id: String, node_id: int, gd: GameData = null
) -> Dictionary:
	if c == null or gd == null:
		return {"ok": false, "reason": "No character or data available.", "reason_code": "invalid_args", "cost_lt": 0}
	if not c.ways_unlocked.has(way_id):
		return {
			"ok": false,
			"reason": "Way '%s' has not been glimpsed." % way_id,
			"reason_code": "not_glimpsed",
			"cost_lt": 0
		}
	var w: Dictionary = way(gd, way_id)
	if w.is_empty():
		return {"ok": false, "reason": "Unknown Way '%s'." % way_id, "reason_code": "unknown_way", "cost_lt": 0}
	var nd: Dictionary = node(gd, way_id, node_id)
	if nd.is_empty():
		return {
			"ok": false,
			"reason": "Unknown node #%d in %s." % [node_id, str(w.get("name", way_id))],
			"reason_code": "unknown_node",
			"cost_lt": 0
		}
	var start_id: int = int(w.get("start_id", 0))
	if node_id == start_id:
		return {
			"ok": false,
			"reason": "The Way's starting node cannot be unallocated; chosen Way slots remain permanent.",
			"reason_code": "root_node",
			"cost_lt": 0
		}
	var open_set: Dictionary = _open_set_for(c, way_id, start_id)
	if not open_set.has(node_id):
		return {
			"ok": false,
			"reason": "Node #%d is not allocated in %s." % [node_id, str(w.get("name", way_id))],
			"reason_code": "not_allocated",
			"cost_lt": 0
		}
	if (
		way_id == AVATAR_WAY_ID
		and str(nd.get("effect", "")) == AVATAR_CAPSTONE_EFFECT
		and (c.avatar_way_id != "" or c.ways_unlocked.size() > BASE_MAX_WAYS)
	):
		return {
			"ok": false,
			"reason": "Cannot unallocate The Avatar Walks after binding a 5th Dao slot.",
			"reason_code": "avatar_fifth_way_bound",
			"cost_lt": 0
		}
	# BFS connectivity check from start_id over (open_set \ {node_id})
	var remain_set: Dictionary = {}
	for raw_oid in open_set.keys():
		var oid: int = int(raw_oid)
		if oid != node_id:
			remain_set[oid] = true
	if remain_set.has(start_id):
		var visited: Dictionary = {start_id: true}
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for nb in neighbors(gd, way_id, cur):
				var nbi: int = int(nb)
				if remain_set.has(nbi) and not visited.has(nbi):
					visited[nbi] = true
					queue.append(nbi)
		var disconnected: int = remain_set.size() - visited.size()
		if disconnected > 0:
			return {
				"ok": false,
				"reason": "Unallocating #%d would disconnect %d downstream Way node(s)." % [node_id, disconnected],
				"reason_code": "would_disconnect",
				"disconnected": disconnected,
				"cost_lt": 0
			}
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"way_id": way_id,
		"node_id": node_id,
		"refunded_points": node_cost(gd),
		"cost_lt": respec_cost_lt(c, gd),
	}


## Unallocates one connectivity-safe leaf node [param node_id] inside [param way_id] (`Council P1-3`),
## refunding `dao_node_cost` (`+2`) points to `c.tree_points` while keeping the 4-5 chosen Way slots
## themselves permanent (`c.ways_unlocked` untouched). Charges either one unreserved *Tẩy Mạch Đan*
## (`use_pill = true`; fails closed with `no_respec_pill`) or `2x` Đạo Đồ node cost via `burn_respec`.
static func unallocate_way_node(
	c: Character,
	way_id: String,
	node_id: int,
	gd: GameData = null,
	db: WorldDB = null,
	use_pill: bool = false
) -> Dictionary:
	var chk: Dictionary = can_unallocate_way_node(c, way_id, node_id, gd)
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
				"reason": "Unallocating this Way node costs %d linh thạch; you have %d." % [fee_lt, c.linh_thach],
				"reason_code": "insufficient_linh_thach",
				"cost_lt": fee_lt
			}
		if db != null:
			MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
		else:
			c.linh_thach -= fee_lt
	var w: Dictionary = way(gd, way_id)
	var wname: String = str(w.get("name", way_id))
	var start_id: int = int(w.get("start_id", 0))
	var nd: Dictionary = node(gd, way_id, node_id)
	var nname: String = str(nd.get("name", "#%d" % node_id))
	var next_open: Array = []
	if c.way_nodes_open.has(way_id) and c.way_nodes_open[way_id] is Array:
		for raw_oid in c.way_nodes_open[way_id] as Array:
			var oid: int = int(raw_oid)
			if oid != node_id and not next_open.has(oid):
				next_open.append(oid)
	if not next_open.has(start_id):
		next_open.push_front(start_id)
	c.way_nodes_open[way_id] = next_open
	var refund_pts: int = int(chk.get("refunded_points", node_cost(gd)))
	c.tree_points += refund_pts
	var new_state: String = way_state(c, gd, way_id)
	var line: String = (
		"The Way %s: unallocated %s (#%d, +%d pts, used Tẩy Mạch Đan)." % [wname, nname, node_id, refund_pts]
		if paid_with_pill
		else (
			"The Way %s: unallocated %s (#%d, +%d pts, -%d linh thạch)." % [wname, nname, node_id, refund_pts, fee_lt]
			if fee_lt > 0
			else "The Way %s: unallocated %s (#%d, +%d pts)." % [wname, nname, node_id, refund_pts]
		)
	)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"way_id": way_id,
		"node_id": node_id,
		"refunded_points": refund_pts,
		"cost_lt": fee_lt,
		"paid_with_pill": paid_with_pill,
		"points_left": c.tree_points,
		"state": new_state,
		"lines": [line],
	}


## Idempotent load-time reconciliation for data-removal migrations (AC-DAO-13, 19, 24; ADR-0016 Decision 4):
static func reconcile_character(c: Character, gd: GameData) -> Dictionary:
	var out := {"refunded_points": 0, "removed_ways": [], "removed_nodes": {}}
	if c == null or gd == null:
		return out
	if gd.file(DATA_FILE).is_empty():
		return out
	var cost_per: int = node_cost(gd)
	var refunded: int = 0
	var removed_ways: Array = []
	var removed_nodes: Dictionary = {}
	c.ways_unlocked = Character.normalize_ways_unlocked(c.ways_unlocked)
	c.way_nodes_open = Character.normalize_way_nodes_open(c.way_nodes_open)
	var all_wids: Array = []
	for wid in c.ways_unlocked:
		all_wids.append(str(wid))
	for raw_wid in c.way_nodes_open.keys():
		var ws: String = str(raw_wid)
		if not all_wids.has(ws):
			all_wids.append(ws)
	var kept_unlocked: Array = []
	var kept_open: Dictionary = {}
	for wid in all_wids:
		var w: Dictionary = way(gd, wid)
		var open_arr: Array = Array(c.way_nodes_open.get(wid, []))
		if w.is_empty():
			# Entire Way was deleted from dao.json: refund every bought non-start node (start_id == 0).
			var seen_del: Dictionary = {}
			var bought_del: int = 0
			for raw_nid in open_arr:
				var nid: int = int(raw_nid)
				if nid != 0 and not seen_del.has(nid):
					seen_del[nid] = true
					bought_del += 1
			refunded += bought_del * cost_per
			removed_ways.append(wid)
			continue
		var start_id: int = int(w.get("start_id", 0))
		var surviving: Array = []
		var missing: Array = []
		var seen_ok: Dictionary = {}
		for raw_nid in open_arr:
			var nid: int = int(raw_nid)
			if seen_ok.has(nid):
				continue
			seen_ok[nid] = true
			if node(gd, wid, nid).is_empty():
				if nid != start_id:
					refunded += cost_per
				missing.append(nid)
			else:
				surviving.append(nid)
		if not missing.is_empty():
			removed_nodes[wid] = missing
		if c.ways_unlocked.has(wid):
			kept_unlocked.append(wid)
			if not surviving.has(start_id) and not node(gd, wid, start_id).is_empty():
				surviving.push_front(start_id)
			kept_open[wid] = surviving
		elif not surviving.is_empty():
			# Stray open nodes for a non-unlocked Way: preserve without duplicating unlock.
			kept_open[wid] = surviving
	c.ways_unlocked = kept_unlocked
	c.way_nodes_open = kept_open
	if c.avatar_way_id != "" and not kept_unlocked.has(c.avatar_way_id):
		c.avatar_way_id = ""
	if refunded > 0:
		c.tree_points += refunded
	out["refunded_points"] = refunded
	out["removed_ways"] = removed_ways
	out["removed_nodes"] = removed_nodes
	return out


## Returns deduplicated combat/rule Effect names held across all open Way nodes on [param c], sorted ascending.
static func held_effects(c: Character, gd: GameData) -> Array:
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return []
	var cat: Dictionary = catalog(gd)
	var seen: Dictionary = {}
	for raw_wid in c.way_nodes_open:
		var arr_v: Variant = c.way_nodes_open[raw_wid]
		if not (arr_v is Array) or (arr_v as Array).is_empty():
			continue
		var wid: String = raw_wid if raw_wid is String else str(raw_wid)
		var g: Dictionary = _graph_for_cat(cat, wid)
		if g.is_empty():
			continue
		var fx_map: Dictionary = g["effect_by_id"] as Dictionary
		if fx_map.is_empty():
			continue
		for raw_nid in arr_v as Array:
			var nid: int = int(raw_nid)
			var eff_v: Variant = fx_map.get(nid, null)
			if eff_v != null:
				seen[eff_v] = true
	if seen.is_empty():
		return []
	var out: Array = seen.keys()
	if out.size() > 1:
		out.sort()
	return out


## Returns deduplicated rare Way art IDs owned across all open Way nodes on [param c], sorted ascending.
static func held_arts(c: Character, gd: GameData) -> Array:
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return []
	var seen: Dictionary = {}
	for raw_wid in c.way_nodes_open.keys():
		var wid: String = str(raw_wid)
		var g: Dictionary = _graph_for(gd, wid)
		if g.is_empty():
			continue
		var arr_v: Variant = c.way_nodes_open.get(raw_wid, null)
		if not (arr_v is Array):
			continue
		var nodes_arr: Array = g["nodes"] as Array
		var is_dense: bool = bool(g["dense"])
		var n_map: Dictionary = g["node_by_id"] as Dictionary
		var n_count: int = nodes_arr.size()
		for raw_nid in arr_v as Array:
			var nid: int = int(raw_nid)
			var nd: Dictionary
			if is_dense:
				if nid < 0 or nid >= n_count:
					continue
				nd = nodes_arr[nid] as Dictionary
			else:
				var mv: Variant = n_map.get(nid, null)
				if not (mv is Dictionary):
					continue
				nd = mv as Dictionary
			if nd.has("art") and nd["art"] != null:
				var av: Variant = nd["art"]
				var aid: String = str((av as Dictionary).get("id", "")) if av is Dictionary else str(av)
				if aid != "":
					seen[aid] = true
	if seen.is_empty():
		return []
	var out: Array = seen.keys()
	out.sort()
	return out


## Formulas D3 (`design/gdd/dao.md`, `AC-DAO-11`, `ADR-0016` Decision 5): Splits [param points_total] for an NPC holding a Way into:
static func npc_point_split(c: Character, gd: GameData, points_total: int) -> Dictionary:
	var pts: int = maxi(0, points_total)
	if c == null or c.is_player or c.is_beast or c.ways_unlocked.is_empty() or pts <= 0:
		return {"p_npc": 0, "map_points": pts, "power_mult": 1.0}
	var c_dao: int = 298
	var dao_premium: float = 1.0
	var share: float = 0.25
	if gd != null:
		var cat: Dictionary = catalog(gd)
		if bool(cat.get("frozen", false)):
			c_dao = int(cat["c_dao"])
			dao_premium = float(cat["dao_premium"])
			share = float(cat["npc_dao_share"])
		else:
			var consts: Dictionary = cat["constants"] as Dictionary
			var c_cost: int = maxi(1, int(consts.get("dao_node_cost", 2)))
			var n_count: int = maxi(2, int(consts.get("dao_node_count", 150)))
			c_dao = (n_count - 1) * c_cost
			dao_premium = float(consts.get("dao_premium", 1.0))
			share = clampf(float(consts.get("npc_dao_share", 0.25)), 0.0, 0.99)
	var p_npc: int = mini(c_dao, int(floorf(share * float(pts))))
	var map_points: int = pts - p_npc
	if map_points <= 0:
		p_npc = maxi(0, pts - 1)
		map_points = pts - p_npc
	var power_mult: float = (
		(float(map_points) + dao_premium * float(p_npc)) / float(map_points) if map_points > 0 else 1.0
	)
	return {"p_npc": p_npc, "map_points": map_points, "power_mult": power_mult}


## Returns the Formulas D3 `power_mult` for a non-player, non-beast NPC holding an abstract Way
static func npc_power_mult(c: Character, gd: GameData) -> float:
	if (
		c == null
		or gd == null
		or c.is_player
		or c.is_beast
		or c.ways_unlocked.is_empty()
		or not c.way_nodes_open.is_empty()
	):
		return 1.0
	var cat: Dictionary = catalog(gd)
	var pts_by_lv: PackedInt32Array = _ensure_ladder_lut(cat, gd)
	var lv: int = c.level
	if lv <= 0:
		var sfl_by_realm: Array = cat.get("stage_first_by_realm", [])
		if not sfl_by_realm.is_empty():
			var ri: int = clampi(c.realm_index, 0, sfl_by_realm.size() - 1)
			var row: PackedInt32Array = sfl_by_realm[ri] as PackedInt32Array
			if not row.is_empty():
				lv = row[clampi(c.stage, 0, row.size() - 1)]
			else:
				lv = Ladder.stage_first_level(gd, c.realm_index, c.stage)
		else:
			lv = Ladder.stage_first_level(gd, c.realm_index, c.stage)
	var pts_total: int = pts_by_lv[lv] if (lv >= 0 and lv < pts_by_lv.size()) else Ladder.points_total(gd, lv)
	if pts_total <= 0:
		return 1.0
	var c_dao: int
	var dao_premium: float
	var share: float
	if bool(cat.get("frozen", false)):
		c_dao = int(cat["c_dao"])
		dao_premium = float(cat["dao_premium"])
		share = float(cat["npc_dao_share"])
	else:
		var consts: Dictionary = cat["constants"] as Dictionary
		var c_cost: int = maxi(1, int(consts.get("dao_node_cost", 2)))
		var n_count: int = maxi(2, int(consts.get("dao_node_count", 150)))
		c_dao = (n_count - 1) * c_cost
		dao_premium = float(consts.get("dao_premium", 1.0))
		share = clampf(float(consts.get("npc_dao_share", 0.25)), 0.0, 0.99)
	var p_npc: int = mini(c_dao, int(floorf(share * float(pts_total))))
	var map_points: int = pts_total - p_npc
	if map_points <= 0:
		p_npc = maxi(0, pts_total - 1)
		map_points = pts_total - p_npc
	return (float(map_points) + dao_premium * float(p_npc)) / float(map_points) if map_points > 0 else 1.0


## Deterministic Core Formation+ NPC Way assignment (`dao.md` Rule 11, Formulas D3, `AC-DAO-12`, `AC-DAO-25`).
static func npc_roll_way(
	c: Character,
	gd: GameData,
	db: WorldDB,
	game_seed_str: String,
	rng: RandomNumberGenerator = null,
	year: int = 0,
	season: int = 0
) -> String:
	if c == null or gd == null or c.is_player or c.is_beast:
		return ""
	if c.realm_index < 2:
		return ""
	if not c.ways_unlocked.is_empty():
		return ""
	if gd.file(DATA_FILE).is_empty():
		return ""
	var chance: float = clampf(float(constants(gd).get("npc_dao_chance", 0.5)), 0.0, 1.0)
	var r: RandomNumberGenerator
	if rng != null and game_seed_str == "":
		r = rng
	else:
		r = RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("npc_dao:%s:%s:%d" % [game_seed_str, c.id, c.realm_index])
	if not RngUtils.chance(r, chance):
		return ""
	var elig: PackedStringArray = eligible_ways(c, gd)
	if elig.is_empty():
		return ""
	var pick_idx: int = r.randi_range(0, elig.size() - 1)
	var way_id: String = elig[pick_idx]
	c.ways_unlocked = [way_id]
	log_npc_way_fact(db, gd, c.id, c.name, c.location_id, c.realm_index, way_id, year, season)
	return way_id


## Resolves [param way_id] against the live `dao.json` catalog in [param gd], falling back to
static func resolve_live_way_id(gd: GameData, way_id: String, fallback_id: String = "") -> String:
	if gd == null:
		return ""
	var wid: String = way_id.strip_edges()
	if wid != "" and not way(gd, wid).is_empty():
		return wid
	var fb: String = fallback_id.strip_edges()
	if fb != "" and not way(gd, fb).is_empty():
		return fb
	return ""


## Writes **one** canonical WorldDB `"npc_dao_way"` fact record for an NPC Way assignment or awakening
static func log_npc_way_fact(
	db: WorldDB,
	gd: GameData,
	person_id: String,
	person_name: String,
	location_id: String,
	realm_index: int,
	way_id: String,
	year: int = 0,
	season: int = 0
) -> void:
	if db == null or person_id == "" or way_id == "":
		return
	var eff_year: int = year
	var eff_season: int = season
	if eff_year == 0 and eff_season == 0:
		var now_s: int = Ties.now(db)
		if now_s > 0:
			var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
			eff_year = now_s / spy
			eff_season = now_s % spy
	var w: Dictionary = way(gd, way_id) if gd != null else {}
	var wname: String = str(w.get("name", way_id))
	var wgloss: String = str(w.get("gloss", ""))
	var places_arr: Array = [location_id] if location_id != "" else []
	var actor_nm: String = person_name if person_name != "" else person_id
	db.log_event(
		eff_year,
		eff_season,
		"npc_dao_way",
		"%s comprehends %s." % [actor_nm, wname],
		[person_id],
		places_arr,
		[],
		{
			"way_id": way_id,
			"way_name": wname,
			"way_gloss": wgloss,
			"realm": realm_index,
			"fact": true,
			"text_key": "history.npc_dao_way",
			"text_params": {"actor": actor_nm, "way_name": wname, "way_id": way_id},
		}
	)


static func _scripted_trigger_met(scripted: Dictionary, realm_index: int, stage: int, force_event: bool) -> bool:
	if force_event:
		return true
	var trigger: String = str(scripted.get("trigger", "on_kd_late_or_na")).strip_edges()
	match trigger:
		"on_kd_late_or_na":
			return realm_index > 2 or (realm_index == 2 and stage >= 2)
		"on_na_breakthrough":
			return realm_index >= 3
	return false


## Evaluates and awakens an authored scripted future Dao on [param c] when eligible:
static func _resolve_scripted(sd: Dictionary, gd: GameData, r_idx: int, stg: int, force_event: bool) -> Dictionary:
	if sd.is_empty() or bool(sd.get("awakened", false)):
		return {}
	if not _scripted_trigger_met(sd, r_idx, stg, force_event):
		return {}
	var raw_way: String = str(sd.get("way_id", "")).strip_edges()
	var resolved: String = resolve_live_way_id(gd, raw_way, str(sd.get("alpha_way_id", "")).strip_edges())
	if resolved == "":
		return {}
	var sd_copy: Dictionary = sd.duplicate(true)
	sd_copy["awakened"] = true
	return {
		"resolved": resolved,
		"canonical": raw_way if raw_way != "" else resolved,
		"facet": str(sd.get("facet", "")).strip_edges(),
		"sd": sd_copy
	}


## Resolves scripted Way awakening on a [Character], updates its Way fields, logs a fact, and returns the Way ID.
static func try_awaken_scripted(
	c: Character, gd: GameData, db: WorldDB, year: int = 0, season: int = 0, force_event: bool = false
) -> String:
	if c == null or gd == null or c.is_player or c.is_beast or not c.ways_unlocked.is_empty():
		return ""
	var res: Dictionary = _resolve_scripted(c.scripted_dao, gd, c.realm_index, c.stage, force_event)
	if res.is_empty():
		return ""
	var resolved: String = str(res["resolved"])
	c.ways_unlocked = [resolved]
	if c.canonical_dao == "":
		c.canonical_dao = str(res["canonical"])
	if c.dao_facet == "" and str(res["facet"]) != "":
		c.dao_facet = str(res["facet"])
	c.scripted_dao = res["sd"]
	log_npc_way_fact(db, gd, c.id, c.name, c.location_id, c.realm_index, resolved, year, season)
	return resolved


## Record-level counterpart to [method try_awaken_scripted] operating on a WorldDB person Dictionary.
static func try_awaken_scripted_rec(
	rec: Dictionary, gd: GameData, db: WorldDB, year: int = 0, season: int = 0, force_event: bool = false
) -> String:
	if rec.is_empty() or gd == null or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return ""
	var wu_v: Variant = rec.get("ways_unlocked", null)
	if wu_v is Array and not (wu_v as Array).is_empty():
		return ""
	var sd_v: Variant = rec.get("scripted_dao", null)
	if not (sd_v is Dictionary):
		return ""
	var r_idx: int = int(rec.get("realm_index", 0))
	var res: Dictionary = _resolve_scripted(sd_v as Dictionary, gd, r_idx, int(rec.get("stage", 0)), force_event)
	if res.is_empty():
		return ""
	var resolved: String = str(res["resolved"])
	rec["ways_unlocked"] = [resolved]
	if str(rec.get("canonical_dao", "")).strip_edges() == "":
		rec["canonical_dao"] = str(res["canonical"])
	if str(rec.get("dao_facet", "")).strip_edges() == "" and str(res["facet"]) != "":
		rec["dao_facet"] = str(res["facet"])
	rec["scripted_dao"] = res["sd"]
	log_npc_way_fact(
		db,
		gd,
		str(rec.get("id", "")),
		str(rec.get("name", "")),
		str(rec.get("location_id", "")),
		r_idx,
		resolved,
		year,
		season
	)
	return resolved


## Returns all WorldDB `"npc_dao_way"` fact records referencing [param person_id] (`AC-DAO-25`).
static func npc_way_facts(db: WorldDB, person_id: String) -> Array:
	var out: Array = []
	if db == null or person_id == "":
		return out
	for ev in db.events_of(person_id):
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == "npc_dao_way":
			out.append(ev)
	return out


## Canonical StatSheet Breakdown source string for a Way node: `"The Way: <way> — <node>"`.
static func source_name(way_name: String, node_name: String) -> String:
	return "The Way: %s — %s" % [way_name, node_name]


## Injects all open Way stat lines for [param c] straight into [param sheet] under `StatSheet.KIND_WAY`.
static func add_mods_to_sheet(c: Character, gd: GameData, sheet: StatSheet) -> void:
	if c == null or sheet == null or gd == null or c.way_nodes_open.is_empty():
		return
	var wids: Array = c.way_nodes_open.keys()
	if wids.size() > 1:
		wids.sort()
	for raw_wid in wids:
		var wid: String = str(raw_wid)
		var arr_v: Variant = c.way_nodes_open.get(raw_wid, null)
		if not (arr_v is Array) or (arr_v as Array).is_empty():
			continue
		var w: Dictionary = way(gd, wid)
		var g: Dictionary = _graph_for(gd, wid)
		if w.is_empty() or g.is_empty():
			continue
		var way_name: String = str(w.get("name", wid))
		var scale: float = way_stat_scale(c, wid)
		var nodes_arr: Array = g["nodes"] as Array
		var is_dense: bool = bool(g["dense"])
		var n_map: Dictionary = g["node_by_id"] as Dictionary
		var n_count: int = nodes_arr.size()
		for raw_nid in arr_v as Array:
			var nid: int = int(raw_nid)
			var nd: Dictionary
			if is_dense:
				if nid < 0 or nid >= n_count:
					continue
				nd = nodes_arr[nid] as Dictionary
			else:
				var mv: Variant = n_map.get(nid, null)
				if not (mv is Dictionary):
					continue
				nd = mv as Dictionary
			var mods_v: Variant = nd.get("mods", null)
			if not (mods_v is Array) or (mods_v as Array).is_empty():
				continue
			var src: String = source_name(way_name, str(nd.get("name", "#%d" % nid)))
			for m_item in mods_v as Array:
				var m: Dictionary = m_item as Dictionary
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0)) * scale
				if st == "" or val == 0.0:
					continue
				var sc_v: Variant = m.get("scope", null)
				if sc_v is Array and not (sc_v as Array).is_empty():
					sheet.add_mod(src, st, val, StatSheet.KIND_WAY, sc_v as Array)
				else:
					sheet.add_mod(src, st, val, StatSheet.KIND_WAY)


static func _add_mods_fast(c: Character, gd: GameData, sheet: StatSheet, include_scoped: bool) -> void:
	if c == null or sheet == null or gd == null or c.way_nodes_open.is_empty():
		return
	var cat: Dictionary = catalog(gd)
	for raw_wid in c.way_nodes_open:
		var arr_v: Variant = c.way_nodes_open[raw_wid]
		if not (arr_v is Array) or (arr_v as Array).is_empty():
			continue
		var wid: String = raw_wid if raw_wid is String else str(raw_wid)
		var g: Dictionary = _graph_for_cat(cat, wid)
		if g.is_empty():
			continue
		var scale: float = way_stat_scale(c, wid)
		if bool(g["dense"]):
			var p_off: PackedInt32Array = g["plain_off"] as PackedInt32Array
			var p_stat: PackedStringArray = g["plain_stat"] as PackedStringArray
			var p_val: PackedFloat64Array = g["plain_val"] as PackedFloat64Array
			var s_off: PackedInt32Array = g["scoped_off"] as PackedInt32Array if include_scoped else PackedInt32Array()
			var s_stat: PackedStringArray = (
				g["scoped_stat"] as PackedStringArray if include_scoped else PackedStringArray()
			)
			var s_val: PackedFloat64Array = (
				g["scoped_val"] as PackedFloat64Array if include_scoped else PackedFloat64Array()
			)
			var s_scopes: Array = g["scoped_scopes"] as Array if include_scoped else []
			var has_scoped: bool = include_scoped and not s_stat.is_empty()
			var n_count: int = p_off.size() - 1
			for raw_nid in arr_v as Array:
				var nid: int = int(raw_nid)
				if nid < 0 or nid >= n_count:
					continue
				var lo: int = p_off[nid]
				var hi: int = p_off[nid + 1]
				if hi > lo:
					sheet.add_numeric_slice(p_stat, p_val, lo, hi, scale)
				if has_scoped:
					for sidx in range(s_off[nid], s_off[nid + 1]):
						sheet.add_scoped_combat_mod(s_stat[sidx], s_val[sidx] * scale, s_scopes[sidx] as Array)
			continue
		var n_map: Dictionary = g["node_by_id"] as Dictionary
		for raw_nid in arr_v as Array:
			var mv: Variant = n_map.get(int(raw_nid), null)
			if not (mv is Dictionary):
				continue
			var mods_v: Variant = (mv as Dictionary).get("mods", null)
			if not (mods_v is Array) or (mods_v as Array).is_empty():
				continue
			for m_item in mods_v as Array:
				var m: Dictionary = m_item as Dictionary
				var sc_v: Variant = m.get("scope", null)
				var has_sc: bool = sc_v is Array and not (sc_v as Array).is_empty()
				if has_sc and not include_scoped:
					continue
				var st: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0)) * scale
				if st == "" or val == 0.0:
					continue
				if has_sc:
					sheet.add_scoped_combat_mod(st, val, sc_v as Array)
				else:
					sheet.add_mod_num(st, val)


## Fast numeric-only Way modifier injection for [method StatSheet.build_numeric] (zero source String allocations).
static func add_mods_numeric(c: Character, gd: GameData, sheet: StatSheet) -> void:
	_add_mods_fast(c, gd, sheet, false)


## Fast combat-mode Way modifier injection for [method StatSheet._build_combat_pre_item_into].
static func add_mods_combat(c: Character, gd: GameData, sheet: StatSheet) -> void:
	_add_mods_fast(c, gd, sheet, true)


## Maximum guard conditions allowed per art/talisman on [param c]: `2` with Kỳ Đạo capstone
static func max_guards_per_art(c: Character, gd: GameData) -> int:
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return 1
	return 2 if held_effects(c, gd).has(TWO_GUARDS_EFFECT) else 1


## Canonical R8 Pre-Fight Preparation Choice definitions (`_shared-rules-decisions.md` R8).
static func prep_choice_catalog(gd: GameData = null) -> Array:
	if gd != null and gd.registry != null and gd.registry.has_file("combat_engine"):
		var raw_pc: Variant = gd.file("combat_engine").get("PREP_CHOICES", null)
		if raw_pc is Array and not (raw_pc as Array).is_empty():
			return (raw_pc as Array).duplicate(true)
		if raw_pc is Dictionary and not (raw_pc as Dictionary).is_empty():
			var from_dict: Array = []
			var ks: Array = (raw_pc as Dictionary).keys()
			ks.sort()
			for k in ks:
				var v: Variant = (raw_pc as Dictionary)[k]
				if v is Dictionary:
					var entry: Dictionary = (v as Dictionary).duplicate(true)
					if not entry.has("id"):
						entry["id"] = str(k)
					from_dict.append(entry)
			if not from_dict.is_empty():
				return from_dict
	if gd != null and gd.registry != null and gd.registry.has_file(DATA_FILE):
		var dao_pc: Variant = gd.file(DATA_FILE).get("prep_choices", null)
		if dao_pc is Array and not (dao_pc as Array).is_empty():
			return (dao_pc as Array).duplicate(true)
	_cache_mutex.lock()
	if _fallback_prep_choices.is_empty():
		var tmp_reg := DataRegistry.new()
		var loaded: Variant = tmp_reg.load_json_file("res://assets/data/%s.json" % DATA_FILE)
		if loaded is Dictionary:
			var arr_v: Variant = (loaded as Dictionary).get("prep_choices", [])
			if arr_v is Array:
				_fallback_prep_choices = (arr_v as Array).duplicate(true)
	var out: Array = _fallback_prep_choices.duplicate(true)
	_cache_mutex.unlock()
	return out


## Enumerates active R8 Pre-Fight Preparation Choice descriptors unlocked by [param c]'s open Ways.
static func available_prep_choices(c: Character, gd: GameData, situation: String = "all") -> Array:
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return []
	var effects_arr: Array = held_effects(c, gd)
	if effects_arr.is_empty():
		return []
	var eff_set: Dictionary = {}
	for e in effects_arr:
		eff_set[str(e)] = true
	var sit: String = situation.strip_edges().to_lower()
	var filter_sit: bool = sit != "" and sit != "all"
	var out: Array = []
	for raw_def in prep_choice_catalog(gd):
		if not (raw_def is Dictionary):
			continue
		var d: Dictionary = raw_def as Dictionary
		var req_eff: String = str(d.get("requires_effect", ""))
		if req_eff != "" and not eff_set.has(req_eff):
			continue
		var allowed: Array = []
		for s_item in Array(d.get("allowed_situations", ["foreseen"])):
			var s_norm: String = str(s_item).strip_edges().to_lower()
			if s_norm != "" and not allowed.has(s_norm):
				allowed.append(s_norm)
		var amb_eff: String = str(d.get("ambush_effect", ""))
		if amb_eff != "" and eff_set.has(amb_eff) and not allowed.has("ambush"):
			allowed.append("ambush")
		var blind_eff: String = str(d.get("blind_effect", ""))
		if blind_eff != "" and eff_set.has(blind_eff) and not allowed.has("blind"):
			allowed.append("blind")
		var allowed_now: bool = (not filter_sit) or allowed.has(sit)
		if filter_sit and not allowed_now:
			continue
		var wid: String = str(d.get("way", ""))
		var w_dict: Dictionary = way(gd, wid) if wid != "" else {}
		var mode_s: String = str(d.get("mode", "single"))
		var cap_raised: bool = false
		var cr_one: String = str(d.get("cap_raise_effect", ""))
		if cr_one != "" and eff_set.has(cr_one):
			cap_raised = true
		for cr_any in Array(d.get("cap_raise_effects", [])):
			if eff_set.has(str(cr_any)):
				cap_raised = true
				break
		var min_v: int = int(d.get("min", 0))
		var max_v: int = int(d.get("max", 0))
		var max_picks: int = int(d.get("max_picks", 1))
		var min_picks: int = 0
		if not cap_raised and str(d.get("id", "")) == "vuc_rules" and eff_set.has("Within My Domain, I Decide"):
			cap_raised = true
		if cap_raised:
			var raised_cap: int = int(
				d.get("cap_raise_to", d.get("cap_raise_max", max_v if mode_s == "int_range" else max_picks))
			)
			if mode_s == "int_range":
				max_v = maxi(max_v, raised_cap)
			else:
				max_picks = maxi(max_picks, raised_cap)
		if sit == "blind" and d.has("blind_max"):
			if mode_s == "int_range":
				max_v = mini(max_v, int(d.get("blind_max", max_v)))
			else:
				max_picks = mini(max_picks, int(d.get("blind_max", max_picks)))
		var mp_eff: String = str(d.get("min_picks_effect", ""))
		if mp_eff == "" and str(d.get("id", "")) == "kiep_trials":
			mp_eff = "Walk Into the Storm"
		if mp_eff != "" and eff_set.has(mp_eff) and (sit == "foreseen" or not filter_sit):
			min_picks = maxi(min_picks, int(d.get("min_picks_foreseen", 1)))
		var opts: Array = []
		for raw_o in Array(d.get("options", [])):
			var os: String = str(raw_o).strip_edges()
			if os != "":
				opts.append(os)
		var def_val: Variant = d.get(
			"default",
			(
				min_v
				if mode_s == "int_range"
				else ([] if mode_s == "multi" else (str(opts[0]) if not opts.is_empty() else ""))
			)
		)
		if mode_s == "int_range":
			def_val = clampi(int(def_val), min_v, max_v)
		elif mode_s == "multi" and def_val is Array:
			def_val = (def_val as Array).slice(0, max_picks)
		(
			out
			. append(
				{
					"id": str(d.get("id", "")),
					"way": wid,
					"way_name": str(w_dict.get("name", wid)),
					"requires_effect": req_eff,
					"allowed_situations": allowed,
					"allowed_in_situation": allowed_now,
					"mode": mode_s,
					"min": min_v,
					"max": max_v,
					"min_picks": min_picks,
					"max_picks": max_picks,
					"options": opts,
					"default": def_val,
				}
			)
		)
	return out


## Finds a single unlocked R8 preparation choice descriptor by [param source_id], or `{}` if locked/unavailable.
static func prep_choice_spec(c: Character, gd: GameData, source_id: String, situation: String = "all") -> Dictionary:
	var sid: String = source_id.strip_edges()
	if sid == "":
		return {}
	for raw_item in available_prep_choices(c, gd, situation):
		var item: Dictionary = raw_item as Dictionary
		if str(item.get("id", "")) == sid:
			return item
	return {}


## Validates and normalizes [param value] against an R8 preparation choice [param spec] from
static func validate_prep_choice_value(spec: Dictionary, value: Variant) -> Dictionary:
	if spec.is_empty():
		return {"ok": false, "value": null, "reason": "Unknown or locked preparation choice."}
	var sid: String = str(spec.get("id", ""))
	var mode_s: String = str(spec.get("mode", "single"))
	if mode_s == "int_range":
		var iv: int = 0
		if value is int:
			iv = int(value)
		elif value is float and is_finite(float(value)) and float(value) == floor(float(value)):
			iv = int(value)
		elif value is String and (value as String).strip_edges().is_valid_int():
			iv = (value as String).strip_edges().to_int()
		else:
			return {"ok": false, "value": null, "reason": "Choice '%s' expects an integer." % sid}
		var lo: int = int(spec.get("min", 0))
		var hi: int = int(spec.get("max", 0))
		if iv < lo or iv > hi:
			return {
				"ok": false, "value": null, "reason": "Choice '%s' value %d out of range [%d, %d]." % [sid, iv, lo, hi]
			}
		return {"ok": true, "value": iv, "reason": ""}
	var opts: Array = Array(spec.get("options", []))
	if mode_s == "single":
		var sv: String = str(value).strip_edges()
		if sv == "":
			return {"ok": true, "value": "", "reason": ""}
		if not opts.is_empty() and not opts.has(sv):
			return {"ok": false, "value": null, "reason": "Option '%s' is not valid for '%s'." % [sv, sid]}
		return {"ok": true, "value": sv, "reason": ""}
	# mode == "multi"
	var picks: Array = []
	if value is Array:
		var seen: Dictionary = {}
		for raw_p in value as Array:
			var ps: String = str(raw_p).strip_edges()
			if ps == "":
				continue
			if not opts.is_empty() and not opts.has(ps):
				return {"ok": false, "value": null, "reason": "Option '%s' is not valid for '%s'." % [ps, sid]}
			if not seen.has(ps):
				seen[ps] = true
				picks.append(ps)
	elif value is String:
		var ps1: String = (value as String).strip_edges()
		if ps1 != "":
			if not opts.is_empty() and not opts.has(ps1):
				return {"ok": false, "value": null, "reason": "Option '%s' is not valid for '%s'." % [ps1, sid]}
			picks.append(ps1)
	else:
		return {"ok": false, "value": null, "reason": "Choice '%s' expects an Array or String option." % sid}
	var max_p: int = maxi(1, int(spec.get("max_picks", 1)))
	if picks.size() > max_p:
		return {
			"ok": false,
			"value": null,
			"reason": "Choice '%s' allows at most %d pick(s) (got %d)." % [sid, max_p, picks.size()]
		}
	var min_p: int = maxi(0, int(spec.get("min_picks", 0)))
	if picks.size() < min_p:
		return {"ok": false, "value": null, "reason": "Choice '%s' requires at least %d pick(s)." % [sid, min_p]}
	return {"ok": true, "value": picks, "reason": ""}


static func _open_set_for(c: Character, way_id: String, start_id: int) -> Dictionary:
	var out: Dictionary = {}
	if c == null:
		return out
	if c.ways_unlocked.has(way_id):
		out[start_id] = true
	var arr_v: Variant = c.way_nodes_open.get(way_id, null)
	if arr_v is Array:
		for raw_nid in arr_v as Array:
			out[int(raw_nid)] = true
	return out


static func _rival_conflict_with(way_id: String, nd: Dictionary, by_ref: Dictionary, by_eff: Dictionary) -> Dictionary:
	var nid: int = int(nd.get("id", -1))
	var my_ref: String = "%s:%d" % [way_id, nid]
	var my_eff: String = str(nd.get("effect", ""))
	var rivals_v: Variant = nd.get("rivals", [])
	if rivals_v is Array:
		for rv in rivals_v as Array:
			var rs: String = str(rv)
			if by_ref.has(rs):
				return by_ref[rs] as Dictionary
			if by_eff.has(rs):
				return by_eff[rs] as Dictionary
	# Symmetric safety check if a held capstone lists us as a rival
	for held_ref in by_ref.keys():
		var info: Dictionary = by_ref[held_ref] as Dictionary
		var hr: Array = Array(info.get("rivals", []))
		if hr.has(my_ref) or (my_eff != "" and hr.has(my_eff)):
			return info
	return {}


static func _empty_catalog() -> Dictionary:
	return {
		"src": {},
		"realms_src": {},
		"frozen": false,
		"schema_version": 0,
		"baseline": "",
		"constants": {},
		"c_cost": 2,
		"c_dao": 298,
		"dao_premium": 1.0,
		"npc_dao_share": 0.25,
		"way_ids": PackedStringArray(),
		"way_by_id": {},
		"categories": {},
		"graphs": {},
		"affinity_profiles": {},
		"ladder_ready": false,
		"pts_by_lv": PackedInt32Array(),
		"stage_first_by_realm": [],
	}


static func _refresh_catalog_scalars(cat: Dictionary, src: Dictionary) -> void:
	var consts_v: Variant = src.get("constants", {})
	var consts: Dictionary = consts_v as Dictionary if consts_v is Dictionary else {}
	var c_cost: int = maxi(1, int(consts.get("dao_node_cost", 2)))
	var n_count: int = maxi(2, int(consts.get("dao_node_count", 150)))
	cat["constants"] = consts
	cat["c_cost"] = c_cost
	cat["c_dao"] = (n_count - 1) * c_cost
	cat["dao_premium"] = float(consts.get("dao_premium", 1.0))
	cat["npc_dao_share"] = clampf(float(consts.get("npc_dao_share", 0.25)), 0.0, 0.99)


static func _build_catalog_index(src: Dictionary, realms_src: Dictionary, is_frz: bool) -> Dictionary:
	var way_ids_arr := PackedStringArray()
	var way_by_id: Dictionary = {}
	var cat_set: Dictionary = {}
	var ways_v: Variant = src.get("ways", [])
	if ways_v is Array:
		var ways: Array = ways_v as Array
		way_ids_arr.resize(ways.size())
		var count: int = 0
		for wv in ways:
			if not (wv is Dictionary):
				continue
			var w: Dictionary = wv as Dictionary
			var wid: String = str(w.get("id", ""))
			if wid == "":
				continue
			way_ids_arr[count] = wid
			count += 1
			way_by_id[wid] = w
			var c_str: String = str(w.get("category", "")).strip_edges()
			if c_str != "":
				cat_set[c_str] = true
		if count < way_ids_arr.size():
			way_ids_arr.resize(count)
	var cat := {
		"src": src,
		"realms_src": realms_src,
		"frozen": is_frz,
		"schema_version": int(src.get("schema_version", 0)),
		"baseline": str(src.get("baseline", "")),
		"constants": {},
		"c_cost": 2,
		"c_dao": 298,
		"dao_premium": 1.0,
		"npc_dao_share": 0.25,
		"way_ids": way_ids_arr,
		"way_by_id": way_by_id,
		"categories": cat_set,
		"graphs": {},
		"affinity_profiles": {},
		"ladder_ready": false,
		"pts_by_lv": PackedInt32Array(),
		"stage_first_by_realm": [],
	}
	_refresh_catalog_scalars(cat, src)
	return cat


static func _ensure_ladder_lut(cat: Dictionary, gd: GameData) -> PackedInt32Array:
	if bool(cat.get("ladder_ready", false)):
		return cat["pts_by_lv"] as PackedInt32Array
	var pts_by_lv := PackedInt32Array()
	var stage_first_by_realm: Array = []
	if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
		var realms_arr: Array = gd.realms()
		var cfg: Dictionary = gd.ladder()
		if not realms_arr.is_empty():
			var r_cnt: int = realms_arr.size()
			var lcap: int = int(cfg.get("level_cap", 0))
			if lcap <= 0:
				for i in r_cnt:
					lcap = maxi(lcap, int(Ladder.band(gd, i)[1]))
			lcap = maxi(1, lcap)
			stage_first_by_realm.resize(r_cnt)
			for i in r_cnt:
				var st_cnt: int = maxi(1, gd.stage_count(i))
				var row := PackedInt32Array()
				row.resize(st_cnt)
				for st in st_cnt:
					row[st] = Ladder.stage_first_level(gd, i, st)
				stage_first_by_realm[i] = row
			pts_by_lv.resize(lcap + 1)
			pts_by_lv[0] = 0
			for lv in range(1, lcap + 1):
				pts_by_lv[lv] = Ladder.points_total(gd, lv)
	_cache_mutex.lock()
	if not bool(cat.get("ladder_ready", false)):
		cat["pts_by_lv"] = pts_by_lv
		cat["stage_first_by_realm"] = stage_first_by_realm
		cat["ladder_ready"] = true
	var out_pts: PackedInt32Array = cat["pts_by_lv"] as PackedInt32Array
	_cache_mutex.unlock()
	return out_pts


static func _decode_packed_way(w: Dictionary) -> Dictionary:
	var wid: String = str(w.get("id", ""))
	var facets_v: Variant = w.get("facets", [])
	var facets: Array = facets_v as Array if facets_v is Array else []
	var road_name: String = str(w.get("road_name", ""))
	var mod_pal: Array = []
	var mp_str: String = str(w.get("mods_pack", ""))
	if mp_str != "":
		var mp_lines: PackedStringArray = mp_str.split("\n")
		for line in mp_lines:
			var m_list: Array = []
			if line != "":
				var entries: PackedStringArray = line.split(";")
				for entry in entries:
					var parts: PackedStringArray = entry.split(":")
					if parts.size() >= 3:
						var md: Dictionary = {"stat": parts[0], "value": parts[1].to_float(), "w": parts[2].to_float()}
						if parts.size() >= 4 and parts[3] != "":
							md["scope"] = Array(parts[3].split(","))
						m_list.append(md)
			mod_pal.append(m_list)
	var nodes_arr: Array = []
	var np_str: String = str(w.get("nodes_pack", ""))
	if np_str != "":
		var n_lines: PackedStringArray = np_str.split("\n")
		nodes_arr.resize(n_lines.size())
		for nid in n_lines.size():
			var cols: PackedStringArray = n_lines[nid].split("\t")
			var head: PackedStringArray = cols[0].split(",")
			var kind: String = str(_CODE_KIND.get(head[2], head[2]))
			var fi_s: String = head[3] if head.size() > 3 else ""
			var mi_s: String = head[4] if head.size() > 4 else ""
			var facet_id: String = "root"
			var default_sm: String = ""
			if fi_s != "":
				var fi: int = fi_s.to_int()
				if fi >= 0 and fi < facets.size():
					var fd: Dictionary = facets[fi] as Dictionary
					facet_id = str(fd.get("id", ""))
					default_sm = str(fd.get("small_name", ""))
			var nm: String = (
				cols[1]
				if (cols.size() > 1 and cols[1] != "")
				else (road_name if kind == "road" else (default_sm if kind == "small" else ""))
			)
			var mods_list: Array = []
			if mi_s != "":
				var mi: int = mi_s.to_int()
				if mi >= 0 and mi < mod_pal.size():
					mods_list = (mod_pal[mi] as Array).duplicate(true)
			var rec: Dictionary = {
				"id": nid,
				"x": head[0].to_float(),
				"y": head[1].to_float(),
				"kind": kind,
				"facet": facet_id,
				"name": nm,
				"mods": mods_list
			}
			if cols.size() > 2 and cols[2] != "":
				rec["effect"] = cols[2]
				var tc: String = cols[3] if cols.size() > 3 else ""
				rec["effect_tier"] = str(_CODE_TIER.get(tc, tc))
				rec["hosts"] = ["dao"]
				var hdao_s: String = cols[4] if cols.size() > 4 else ""
				var hdao: Array = [wid] if hdao_s == "" else Array(hdao_s.split(","))
				rec["host_dao"] = hdao
				if hdao.size() > 1:
					rec["shared_minor"] = true
				if cols.size() > 5 and cols[5] != "":
					rec["closes"] = cols[5]
				if cols.size() > 6 and cols[6] != "":
					rec["rivals"] = Array(cols[6].split(","))
				if cols.size() > 7 and cols[7] != "":
					var t_parts: PackedStringArray = cols[7].split("|")
					if t_parts.size() >= 1 and t_parts[0] != "":
						rec["closes_tags"] = Array(t_parts[0].split(","))
					if t_parts.size() >= 2 and t_parts[1] != "":
						rec["requires_tags"] = Array(t_parts[1].split(","))
			if cols.size() > 8 and cols[8] != "":
				rec["art"] = cols[8]
			nodes_arr[nid] = rec
	var edges_arr: Array = []
	var ep_str: String = str(w.get("edges_pack", ""))
	if ep_str != "":
		var rows: PackedStringArray = ep_str.split(";")
		for u in rows.size():
			var row: String = rows[u]
			if row == "":
				continue
			var vs: PackedStringArray = row.split(",")
			for v_str in vs:
				if v_str != "":
					edges_arr.append([u, v_str.to_int()])
	return {"nodes": nodes_arr, "edges": edges_arr}


static func _build_way_graph(w: Dictionary) -> Dictionary:
	var nodes_arr: Array
	var edges_arr: Array
	if w.has("nodes_pack") and not w.has("nodes"):
		var dec: Dictionary = _decode_packed_way(w)
		nodes_arr = dec["nodes"] as Array
		edges_arr = dec["edges"] as Array
	else:
		var nodes_v: Variant = w.get("nodes", [])
		var edges_v: Variant = w.get("edges", [])
		nodes_arr = nodes_v as Array if nodes_v is Array else []
		edges_arr = edges_v as Array if edges_v is Array else []
	var n_count: int = nodes_arr.size()
	var start_id: int = int(w.get("start_id", 0))
	# Fast check for dense 0..N-1 node IDs (zero node_by_id Dictionary allocation when dense!)
	var is_dense: bool = true
	for i in n_count:
		var nv: Variant = nodes_arr[i]
		if not (nv is Dictionary) or int((nv as Dictionary).get("id", -1)) != i:
			is_dense = false
			break
	if is_dense:
		var deg := PackedInt32Array()
		deg.resize(n_count)
		deg.fill(0)
		var e_count: int = edges_arr.size()
		for ei in e_count:
			var e_pair: Array = edges_arr[ei] as Array
			var u: int = int(e_pair[0])
			var v: int = int(e_pair[1])
			if u >= 0 and u < n_count and v >= 0 and v < n_count:
				deg[u] += 1
				deg[v] += 1
		var offsets := PackedInt32Array()
		offsets.resize(n_count + 1)
		var acc: int = 0
		for i in n_count:
			offsets[i] = acc
			acc += deg[i]
		offsets[n_count] = acc
		var targets := PackedInt32Array()
		targets.resize(acc)
		var cursor := offsets.duplicate()
		for ei in e_count:
			var e_pair: Array = edges_arr[ei] as Array
			var u: int = int(e_pair[0])
			var v: int = int(e_pair[1])
			if u >= 0 and u < n_count and v >= 0 and v < n_count:
				var pu: int = cursor[u]
				targets[pu] = v
				cursor[u] = pu + 1
				var pv: int = cursor[v]
				targets[pv] = u
				cursor[v] = pv + 1
		# Pack flat CSR plain/scoped mod tables & sparse effect map once per Way
		var plain_off := PackedInt32Array()
		plain_off.resize(n_count + 1)
		var plain_stat := PackedStringArray()
		var plain_val := PackedFloat64Array()
		var scoped_off := PackedInt32Array()
		scoped_off.resize(n_count + 1)
		var scoped_stat := PackedStringArray()
		var scoped_val := PackedFloat64Array()
		var scoped_scopes: Array = []
		var effect_by_id: Dictionary = {}
		for i in n_count:
			plain_off[i] = plain_stat.size()
			scoped_off[i] = scoped_stat.size()
			var nd: Dictionary = nodes_arr[i] as Dictionary
			if nd.has("effect"):
				var eff_s: String = str(nd["effect"])
				if eff_s != "":
					effect_by_id[i] = eff_s
			var mods_v: Variant = nd.get("mods", null)
			if mods_v is Array and not (mods_v as Array).is_empty():
				for m_item in mods_v as Array:
					if not (m_item is Dictionary):
						continue
					var md: Dictionary = m_item as Dictionary
					var st: String = str(md.get("stat", ""))
					var val: float = float(md.get("value", 0.0))
					if st == "" or val == 0.0:
						continue
					var sc_v: Variant = md.get("scope", null)
					if sc_v is Array and not (sc_v as Array).is_empty():
						scoped_stat.append(st)
						scoped_val.append(val)
						scoped_scopes.append(sc_v as Array)
					else:
						plain_stat.append(st)
						plain_val.append(val)
		plain_off[n_count] = plain_stat.size()
		scoped_off[n_count] = scoped_stat.size()
		return {
			"start_id": start_id,
			"nodes": nodes_arr,
			"edges": edges_arr,
			"dense": true,
			"node_by_id": {},
			"adj_offsets": offsets,
			"adj_targets": targets,
			"adj_map": {},
			"plain_off": plain_off,
			"plain_stat": plain_stat,
			"plain_val": plain_val,
			"scoped_off": scoped_off,
			"scoped_stat": scoped_stat,
			"scoped_val": scoped_val,
			"scoped_scopes": scoped_scopes,
			"effect_by_id": effect_by_id,
		}
	# Sparse fallback (if future Phase D edits deprecate an ID)
	var node_by_id: Dictionary = {}
	var tmp_adj: Dictionary = {}
	var sp_effect_by_id: Dictionary = {}
	for nv in nodes_arr:
		if nv is Dictionary:
			var nd_s: Dictionary = nv as Dictionary
			var nid: int = int(nd_s.get("id", -1))
			node_by_id[nid] = nd_s
			tmp_adj[nid] = PackedInt32Array()
			if nd_s.has("effect"):
				var eff_s: String = str(nd_s["effect"])
				if eff_s != "":
					sp_effect_by_id[nid] = eff_s
	for e_item in edges_arr:
		if e_item is Array and (e_item as Array).size() == 2:
			var u: int = int((e_item as Array)[0])
			var v: int = int((e_item as Array)[1])
			if tmp_adj.has(u) and tmp_adj.has(v):
				var au: PackedInt32Array = tmp_adj[u] as PackedInt32Array
				au.append(v)
				tmp_adj[u] = au
				var av: PackedInt32Array = tmp_adj[v] as PackedInt32Array
				av.append(u)
				tmp_adj[v] = av
	return {
		"start_id": start_id,
		"nodes": nodes_arr,
		"edges": edges_arr,
		"dense": false,
		"node_by_id": node_by_id,
		"adj_offsets": PackedInt32Array(),
		"adj_targets": PackedInt32Array(),
		"adj_map": tmp_adj,
		"plain_off": PackedInt32Array(),
		"plain_stat": PackedStringArray(),
		"plain_val": PackedFloat64Array(),
		"scoped_off": PackedInt32Array(),
		"scoped_stat": PackedStringArray(),
		"scoped_val": PackedFloat64Array(),
		"scoped_scopes": [],
		"effect_by_id": sp_effect_by_id,
	}


static func _graph_for_cat(cat: Dictionary, way_id: String) -> Dictionary:
	var graphs: Dictionary = cat["graphs"] as Dictionary
	_cache_mutex.lock()
	var existing: Variant = graphs.get(way_id, null)
	if existing is Dictionary:
		_cache_mutex.unlock()
		return existing as Dictionary
	_cache_mutex.unlock()
	var by_id: Dictionary = cat["way_by_id"] as Dictionary
	var wv: Variant = by_id.get(way_id, null)
	if not (wv is Dictionary):
		return {}
	var built: Dictionary = _build_way_graph(wv as Dictionary)
	_cache_mutex.lock()
	graphs[way_id] = built
	_cache_mutex.unlock()
	return built


static func _graph_for(gd: GameData, way_id: String) -> Dictionary:
	return _graph_for_cat(catalog(gd), way_id)


static func _is_finite_num(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return not is_nan(f) and not is_inf(f)
	return false


static func _is_forbidden_stat(stat: String) -> bool:
	if _FORBIDDEN_EXACT.has(stat):
		return true
	return stat.ends_with("_mult") or stat.ends_with("_cap") or stat.ends_with("_cap_pct") or stat.contains("_ceiling")


static func _is_open_way(w: Dictionary) -> bool:
	var req_v: Variant = w.get("req", null)
	if not (req_v is Dictionary) or (req_v as Dictionary).is_empty():
		return true
	var req: Dictionary = req_v as Dictionary
	for k in ["elements", "elements_any", "elements_at_least", "variants", "variant", "tech_kinds"]:
		var v: Variant = req.get(k, null)
		if v is Dictionary and not (v as Dictionary).is_empty():
			return false
		if v is Array and not (v as Array).is_empty():
			return false
	if int(req.get("min_base_elements", 0)) > 0:
		return false
	return true


static func _seg_cross(x1: float, y1: float, x2: float, y2: float, x3: float, y3: float, x4: float, y4: float) -> bool:
	var d1: float = (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1)
	var d2: float = (x2 - x1) * (y4 - y1) - (y2 - y1) * (x4 - x1)
	if d1 * d2 >= 0.0:
		return false
	var d3: float = (x4 - x3) * (y1 - y3) - (y4 - y3) * (x1 - x3)
	var d4: float = (x4 - x3) * (y2 - y3) - (y4 - y3) * (x2 - x3)
	return d3 * d4 < 0.0


static func _pseg_sq(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
	var dx: float = bx - ax
	var dy: float = by - ay
	var l2: float = dx * dx + dy * dy
	if l2 < 1e-12:
		var ex: float = px - ax
		var ey: float = py - ay
		return ex * ex + ey * ey
	var t: float = clampf(((px - ax) * dx + (py - ay) * dy) / l2, 0.0, 1.0)
	var cx: float = px - (ax + t * dx)
	var cy: float = py - (ay + t * dy)
	return cx * cx + cy * cy


static func _validate_art_record(art: Variant, where: String, errors: PackedStringArray) -> int:
	if typeof(art) == TYPE_STRING:
		if str(art).strip_edges() == "":
			errors.append("%s: art id string is empty" % where)
		return 0
	if not (art is Dictionary):
		errors.append("%s: art must be a String id or Combat art Dictionary" % where)
		return 0
	var ad: Dictionary = art as Dictionary
	for req_k in ["id", "name", "cost", "cooldown", "parts"]:
		if not ad.has(req_k):
			errors.append("%s: art record missing '%s'" % [where, req_k])
	if not _is_finite_num(ad.get("cost", null)) or float(ad.get("cost", -1.0)) < 0.0:
		errors.append("%s: art cost must be finite >= 0" % where)
	if not _is_finite_num(ad.get("cooldown", null)) or float(ad.get("cooldown", 0.0)) <= 0.0:
		errors.append("%s: art cooldown must be > 0" % where)
	var parts_v: Variant = ad.get("parts", null)
	if not (parts_v is Array) or (parts_v as Array).is_empty():
		errors.append("%s: art parts must be a non-empty Array" % where)
	else:
		var parts: Array = parts_v as Array
		for pi in parts.size():
			var pv: Variant = parts[pi]
			if not (pv is Dictionary):
				errors.append("%s: art.parts[%d] must be a Dictionary" % [where, pi])
				continue
			var pd: Dictionary = pv as Dictionary
			var dtype: String = str(pd.get("type", pd.get("dtype", ""))).to_lower()
			if not _VALID_DAMAGE_TYPES.has(dtype):
				errors.append("%s: art.parts[%d] invalid damage type '%s'" % [where, pi, dtype])
			var wt: Variant = pd.get("share", pd.get("coef", pd.get("c", null)))
			if not _is_finite_num(wt) or float(wt) <= 0.0:
				errors.append("%s: art.parts[%d] must have positive share/coef" % [where, pi])
	return 1 if ad.has("rider") and ad["rider"] != null and str(ad["rider"]) != "" else 0


static func _capstone_contradicts(a: Dictionary, b: Dictionary) -> bool:
	var a_ct: Variant = a.get("closes_tags", null)
	var a_rt: Variant = a.get("requires_tags", null)
	var b_ct: Variant = b.get("closes_tags", null)
	var b_rt: Variant = b.get("requires_tags", null)
	if a_ct is Array and b_rt is Array:
		for t in a_ct as Array:
			if (b_rt as Array).has(t):
				return true
	if b_ct is Array and a_rt is Array:
		for t in b_ct as Array:
			if (a_rt as Array).has(t):
				return true
	var ac: String = str(a.get("closes", "")).to_lower()
	var ar: String = str(a.get("rule", "")).to_lower()
	var bc: String = str(b.get("closes", "")).to_lower()
	var br: String = str(b.get("rule", "")).to_lower()
	if (
		(
			ac.contains("only one sword art")
			and (br.contains("several sword art") or br.contains("multiple sword art") or br.contains("each sword art"))
		)
		or (
			bc.contains("only one sword art")
			and (ar.contains("several sword art") or ar.contains("multiple sword art") or ar.contains("each sword art"))
		)
	):
		return true
	if (
		(ac.contains("cannot slot arts that deal physical") and br.contains("convert to physical"))
		or (bc.contains("cannot slot arts that deal physical") and ar.contains("convert to physical"))
	):
		return true
	if (
		(ac.contains("cannot equip a weapon artifact") and br.contains("weapon artifact"))
		or (bc.contains("cannot equip a weapon artifact") and ar.contains("weapon artifact"))
	):
		return true
	return false
