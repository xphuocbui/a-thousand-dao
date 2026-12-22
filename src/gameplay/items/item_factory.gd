class_name ItemFactory
extends RefCounted
## Generates item records (Dictionaries ready for the WorldDB "items" table):
## linh thảo, đan dược, pháp khí/pháp bảo with affixes, công pháp manuals, materials.
## The engine owns every number: callers (including the LLM event layer) choose only
## category, element, grade within budget and an optional flavor name.
## Design: game-concept.md § Core Mechanics 3-4. Data: items_*.json.
##
## Usage:
## [codeblock]
## var f := ItemFactory.new(gd)
## var sword: Dictionary = f.artifact(rng, 1, 2, "kim", "phi_kiem")   # Trúc Cơ tier, Trung phẩm
## var cp: Dictionary = f.cong_phap(rng, 1, ["hoa"])                   # Huyền giai Hỏa manual
## db.add("items", sword)
## [/codeblock]

const _MAX_CACHE: int = 64

## Base-ID -> preferred Combat Art tag set for Grade 3–4 Masterwork Art rolling (`T1-06`).
## Covers all 32 artifact bases in `assets/data/items_artifacts.json`.
const MASTERWORK_BASE_TAGS := {
	"phi_kiem": ["sword"],
	"thuong": ["spear", "pierce"],
	"mao": ["spear", "pierce", "harpoon"],
	"cung": ["bow", "pierce"],
	"con": ["staff"],
	"sao_do": ["staff", "pole", "wave"],
	"phu": ["heavy", "saber", "sabre"],
	"bua_ren": ["heavy", "hammer", "slam", "quench"],
	"keo_cat": ["sword", "cut", "saber", "sabre"],
	"cham": ["needle", "pierce", "quick"],
	"tien_tieu": ["needle", "pierce", "quick"],
	"lac_thiet": ["heavy", "strike", "fire"],
	"an": ["seal", "heavy"],
	"but_long": ["seal", "talisman"],
	"ban_tinh": ["formation", "coin", "control"],
	"ky": ["formation", "field"],
	"co": ["formation", "song", "bell"],
	"cam": ["song", "echo"],
	"chuong_rong": ["bell", "song", "soul"],
	"phien": ["fan", "wind", "quick"],
	"quat_so": ["fan", "wind", "seal"],
	"chuong": ["bell", "ward"],
	"thuan": ["ward", "body", "stance"],
	"giap": ["ward", "body", "mantle"],
	"dao_bao": ["ward", "body", "mantle", "cleanse"],
	"ho_lo": ["heal", "pill", "cleanse", "buff"],
	"kinh": ["ward", "soul", "light", "quang"],
	"huong_lo": ["soul", "smoke", "heal", "cleanse"],
	"dang": ["soul", "fire", "light", "ward"],
	"loi_truong": ["lightning", "thunder", "bolt"],
	"nhan": ["buff", "ward", "quick"],
	"ngoc_boi": ["ward", "cleanse", "heal", "buff"],
}

var _gd: GameData
static var _gd_cache: Dictionary = {}  # gd_instance_id -> cached tables
static var _l10n_overlay_cache: Dictionary = {}  # "vi|items_named" -> immutable parsed records dict
static var _cache_mutex: Mutex = Mutex.new()
var _local_cache: Dictionary = {}


func _init(gd: GameData) -> void:
	_gd = gd


func _max_realm() -> int:
	if _gd != null and _gd.registry != null and _gd.registry.has_file("cultivation_realms"):
		var n: int = _gd.realms().size()
		if n > 0:
			return n - 1
	return 4


func _rarity_max() -> int:
	if _gd != null and _gd.registry != null and _gd.registry.has_file("items_rarity"):
		return maxi(2, int(_gd.file("items_rarity").get("rarity_max", 6)))
	return 6


static func _arr_int(arr: Array, idx: int, fallback: int, min_val: int = 1) -> int:
	return maxi(min_val, int(arr[clampi(idx, 0, arr.size() - 1)])) if not arr.is_empty() else fallback


static func _arr_float(arr: Array, idx: int, fallback: float) -> float:
	return float(arr[clampi(idx, 0, arr.size() - 1)]) if not arr.is_empty() else fallback


## Gentle rolled-affix tier multiplier (`1.0×` at T0 up to `1.8×` at T4; Council D2).
func affix_tier_scale(realm_tier: int) -> float:
	if _gd == null or _gd.registry == null or not _gd.registry.has_file("items_artifacts"):
		return 1.0
	var arr: Array = Array(_gd.artifacts_file().get("affix_tier_scale", []))
	return _arr_float(arr, realm_tier, 1.0)


static func _roll_affix_entry(rng: RandomNumberGenerator, a: Dictionary, tier_scale: float = 1.0) -> Dictionary:
	var sc: float = maxf(0.1, tier_scale)
	var affix := {
		"id": a.id,
		"word": a.word,
		"stat": a.stat,
		"value": snappedf(rng.randf_range(float(a.min) * sc, float(a.max) * sc), 0.1)
	}
	if a.has("scope"):
		affix["scope"] = Array(a.scope).duplicate()
	return affix


static func _sources_match(
	entry: Dictionary, reg: DataRegistry, cl: Variant, ce: Variant, art: Variant, cp: Variant
) -> bool:
	return (
		is_same(entry.get("reg", null), reg)
		and is_same(entry.get("src_cl", null), cl)
		and is_same(entry.get("src_ce", null), ce)
		and is_same(entry.get("src_art", null), art)
		and is_same(entry.get("src_cp", null), cp)
	)


func _caches() -> Dictionary:
	if _gd == null:
		return {}
	var reg: DataRegistry = _gd.registry
	var cl: Variant = _gd.file("combat_library") if (reg != null and reg.has_file("combat_library")) else null
	var ce: Variant = _gd.file("combat_engine") if (reg != null and reg.has_file("combat_engine")) else null
	var art: Variant = _gd.artifacts_file() if (reg != null and reg.has_file("items_artifacts")) else null
	var cp: Variant = _gd.cong_phap_file() if (reg != null and reg.has_file("items_cong_phap")) else null
	if _gd.is_frozen():
		var gid: int = _gd.get_instance_id()
		_cache_mutex.lock()
		var hit: Variant = _gd_cache.get(gid)
		if (
			hit is Dictionary
			and (hit as Dictionary).get("_wr") is WeakRef
			and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), _gd)
			and _sources_match(hit as Dictionary, reg, cl, ce, art, cp)
		):
			_cache_mutex.unlock()
			return hit as Dictionary
		_cache_mutex.unlock()
		var built: Dictionary = _build_caches(reg, cl, ce, art, cp)
		built["_wr"] = weakref(_gd)
		_cache_mutex.lock()
		var dead_ids: Array = []
		for cid in _gd_cache:
			var hv: Variant = _gd_cache[cid]
			if not (hv is Dictionary) or not ((hv as Dictionary).get("_wr") is WeakRef) or ((hv as Dictionary)["_wr"] as WeakRef).get_ref() == null:
				dead_ids.append(cid)
		for cid in dead_ids: _gd_cache.erase(cid)
		if _gd_cache.size() >= _MAX_CACHE: _gd_cache.clear()
		_gd_cache[gid] = built
		_cache_mutex.unlock()
		return built
	if _local_cache.is_empty() or not _sources_match(_local_cache, reg, cl, ce, art, cp):
		_local_cache = _build_caches(reg, cl, ce, art, cp)
	return _local_cache


func _build_caches(reg: DataRegistry, cl_v: Variant, ce_v: Variant, art_v: Variant, cp_v: Variant) -> Dictionary:
	var arts: Dictionary = (cl_v as Dictionary).get("arts", {}) if cl_v is Dictionary else {}
	var to_engine: Dictionary = (
		(ce_v as Dictionary).get("CHARACTER_MODS", {}).get("scope_element", {}) if ce_v is Dictionary else {}
	)
	var common_by_elem: Dictionary = {}
	var common_staff: Array = []
	var common_all: Array = []
	var authored_by_elem: Dictionary = {}
	var authored_staff: Array = []
	var authored_all: Array = []
	var art_tags: Dictionary = {}
	var art_sources: Dictionary = {}
	for id in arts:
		var a: Dictionary = arts[id]
		var src_s: String = str(a.get("source", ""))
		var el: String = str(a.get("element", ""))
		var aid_s: String = str(id)
		art_sources[aid_s] = src_s
		if src_s == "part_common":
			common_all.append(aid_s)
			var t_arr: Array = Array(a.get("tags", []))
			art_tags[aid_s] = t_arr
			if not common_by_elem.has(el):
				common_by_elem[el] = [aid_s]
			else:
				(common_by_elem[el] as Array).append(aid_s)
			if t_arr.has("staff"):
				common_staff.append(aid_s)
		elif src_s == "part_authored":
			authored_all.append(aid_s)
			var t_arr2: Array = Array(a.get("tags", []))
			art_tags[aid_s] = t_arr2
			if not authored_by_elem.has(el):
				authored_by_elem[el] = [aid_s]
			else:
				(authored_by_elem[el] as Array).append(aid_s)
			if t_arr2.has("staff"):
				authored_staff.append(aid_s)
	for el_k in common_by_elem:
		(common_by_elem[el_k] as Array).sort()
	common_staff.sort()
	common_all.sort()
	for el_k in authored_by_elem:
		(authored_by_elem[el_k] as Array).sort()
	authored_staff.sort()
	authored_all.sort()

	var art_cfg: Dictionary = art_v as Dictionary if art_v is Dictionary else {}
	var affix_by_base: Dictionary = {}
	var all_affixes: Array = art_cfg.get("affixes", [])
	for base_v in art_cfg.get("bases", []):
		if base_v is Dictionary:
			var bd: Dictionary = base_v as Dictionary
			var base_roles: Array = bd.get("roles", [])
			var pool: Array = []
			for a in all_affixes:
				var blocked: bool = false
				for r in a.get("exclude_roles", []):
					if base_roles.has(r):
						blocked = true
						break
				if not blocked:
					pool.append(a)
			affix_by_base[str(bd.get("id", ""))] = pool
	var grades_le: Dictionary = {}
	var all_grades: Array = art_cfg.get("grades", [])
	for gm in 6:
		var g_arr: Array = []
		for g in all_grades:
			if int(g.rank) <= gm:
				g_arr.append(g)
		grades_le[gm] = g_arr

	var cp_cfg: Dictionary = cp_v as Dictionary if cp_v is Dictionary else {}
	var commons_set: Dictionary = {}
	for t in cp_cfg.get("commons_tiers", []):
		commons_set[int(t)] = true
	var gen_bonus_pool: Array = []
	for b in cp_cfg.get("bonus_pool", []):
		if not bool(b.get("authored_only", false)):
			gen_bonus_pool.append(b)
	var cp_by_tk: Dictionary = {}
	for tpl in cp_cfg.get("templates", []):
		var tk: String = "%d|%s" % [int(tpl.tier), str(tpl.tech_kind)]
		if not cp_by_tk.has(tk):
			cp_by_tk[tk] = [tpl]
		else:
			(cp_by_tk[tk] as Array).append(tpl)

	return {
		"reg": reg,
		"src_cl": cl_v,
		"src_ce": ce_v,
		"src_art": art_v,
		"src_cp": cp_v,
		"common_by_elem": common_by_elem,
		"common_staff": common_staff,
		"common_all": common_all,
		"authored_by_elem": authored_by_elem,
		"authored_staff": authored_staff,
		"authored_all": authored_all,
		"art_tags": art_tags,
		"art_sources": art_sources,
		"to_engine": to_engine,
		"affix_by_base": affix_by_base,
		"grades_le": grades_le,
		"commons_set": commons_set,
		"gen_bonus_pool": gen_bonus_pool,
		"cp_by_tk": cp_by_tk,
	}


## Half-up integer rounding (`floor(x + 0.5)`) shared across artifact valuation and Tier-2 appraisal
## (item-database.md Formulas D, market.md F6). Eliminates GDScript/Python rounding drift.
static func round_half_up(x: float) -> int:
	return int(floor(x + 0.5))


# --- Herbs ------------------------------------------------------------------------


## A linh thảo of a template at an age (years).
func herb(template_id: String, age: float) -> Dictionary:
	var t: Dictionary = _gd.herb(template_id)
	return {
		"kind": "herb",
		"template": template_id,
		"name": t.get("name", template_id),
		"element": t.get("element", ""),
		"elements": herb_elements(t),
		"age": maxf(age, 0.0),
		"rarity": int(t.get("rarity", 1)),
		"owner_id": "",
		"plot": -1
	}


## A herb template's elements (Item Database herb catalogue, 2026-11-21): a multi-element herb lists them in
## `elements`; a basic herb has only its `element`. A recipe ingredient of element e accepts any herb listing e.
static func herb_elements(t: Dictionary) -> Array:
	var els: Array = t.get("elements", [])
	return [str(t.element)] if (els.is_empty() and str(t.get("element", "")) != "") else els.duplicate()


## Whether a herb template is one of the five basic herbs (a single element).
static func is_basic_herb(t: Dictionary) -> bool:
	return herb_elements(t).size() <= 1


## Random herb up to a rarity, optionally of an element, with age in [param age_range].
func random_herb(rng: RandomNumberGenerator, rarity_max: int, age_range: Array, element: String = "") -> Dictionary:
	var all_h: Array = _gd.herbs()
	var pool: Array = all_h.filter(
		func(h): return int(h.rarity) <= rarity_max and (element == "" or herb_elements(h).has(element))
	)
	if pool.is_empty():
		pool = all_h.filter(func(h): return int(h.rarity) <= maxi(rarity_max, 1))
	if pool.is_empty():
		pool = all_h
	var t_v: Variant = RngUtils.weighted_pick(
		rng, pool.map(func(h): return {"id": h.id, "weight": 1.0 / maxf(float(h.get("rarity", 1)), 1.0)})
	)
	if not (t_v is Dictionary) or (t_v as Dictionary).is_empty():
		return {}
	return herb(str((t_v as Dictionary).id), RngUtils.range_f(rng, age_range))


## Item Database Formula B: how many mature herbs of [param herb_id] a herb of [param age] counts as. E = x to maturity
## (x = age / mature_years), 1 + s (x - 1) on the plateau to the knee, then E_k 2^((x - knee) / doubling). The knee and
## the doubling are at least K_y and D_y years (x_k,eff = max(x_k, K_y / mature), d_eff = max(d, D_y / mature);
## herb element rework 2026-11-21), so a short-lived herb cannot compound within a few years of planting.
static func equivalents_at(gd: GameData, herb_id: String, age: float) -> float:
	var cfg: Dictionary = gd.file("items_herbs").get("equivalent", {"s": 0.1, "x_k": 3, "d": 0.45})
	var mature: float = maxf(float(gd.herb(herb_id).get("mature_years", 1.0)), 1e-6)
	var x: float = maxf(age, 0.0) / mature
	var s: float = float(cfg.s)
	var xk: float = maxf(float(cfg.x_k), float(cfg.get("K_y", 0.0)) / mature)
	var d: float = maxf(float(cfg.d), float(cfg.get("D_y", 0.0)) / mature)
	if x <= 1.0:
		return x
	if x <= xk:
		return 1.0 + s * (x - 1.0)
	return (1.0 + s * (xk - 1.0)) * pow(2.0, (x - xk) / d)


## A herb's equivalents (Formula B), the number its value, recipes and pill quality read.
func herb_equivalents(item: Dictionary) -> float:
	return equivalents_at(_gd, str(item.template), float(item.get("age", 0.0)))


## Kept for old callers: a herb's equivalents (the logarithmic potency was retired 2026-11-20).
func herb_potency(item: Dictionary) -> float:
	return herb_equivalents(item)


## Market value of a herb (base value x equivalents, at least 1; Item Database Formula B).
func herb_value(item: Dictionary) -> int:
	return maxi(1, int(roundf(float(_gd.herb(item.template).get("base_value", 1)) * herb_equivalents(item))))


# --- Pills ------------------------------------------------------------------------


## A stack of pills of a recipe at a quality rank (0..3).
func pill(recipe_id: String, quality: int, qty: int) -> Dictionary:
	return {
		"kind": "pill",
		"template": recipe_id,
		"name": _gd.recipe(recipe_id).get("name", recipe_id),
		"quality": clampi(quality, 0, 3),
		"qty": maxi(qty, 1),
		"owner_id": ""
	}


## Value of one pill.
func pill_value(item: Dictionary) -> int:
	return int(float(_gd.recipe(item.template).get("price", 1)) * (1.0 + 0.5 * float(item.get("quality", 0))))


# --- Artifacts ----------------------------------------------------------------------


## A pháp khí/pháp bảo. [param realm_tier] = realm index the item is made for,
## [param grade] = 0..4 (Phàm..Cực phẩm). Empty [param element]/[param base_id] roll randomly
## ("none" forces no element). [param flavor_name] overrides the generated name.
## When [param affix_weights] is non-empty (Artifact Refining F4), eligible affixes are filtered
## (including element_bound when elementless), sorted by affix id ascending, and sampled without
## replacement using [param affix_weights] in strict ADR-0002 draw order.
func artifact(
	rng: RandomNumberGenerator,
	realm_tier: int,
	grade: int,
	element: String = "",
	base_id: String = "",
	flavor_name: String = "",
	affix_weights: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = _gd.artifacts_file()
	var base: Dictionary = _gd.artifact_base(base_id)
	if base.is_empty():
		var base_v: Variant = RngUtils.weighted_pick(rng, Array(cfg.get("bases", [])))
		if not (base_v is Dictionary) or (base_v as Dictionary).is_empty():
			return {}
		base = base_v as Dictionary
	var g: Dictionary = _gd.artifact_grade(grade)
	var tier: Dictionary = _gd.artifact_tier(realm_tier)
	var elem: String = element
	if elem == "":
		elem = RngUtils.pick(rng, _gd.element_cycle()) if RngUtils.chance(rng, float(cfg.element_chance)) else ""
	elif elem == "none":
		elem = ""
	var scale: float = float(g.power_mult) * float(tier.power_scale)
	var aff_scale: float = affix_tier_scale(realm_tier)
	var affixes: Array = []
	if not affix_weights.is_empty():
		affixes = roll_weighted_affixes(rng, str(base.id), elem, int(g.affixes), affix_weights, realm_tier)
	else:
		var n_aff: int = int(g.affixes)
		if n_aff > 0:
			var cached_aff: Variant = (_caches().affix_by_base as Dictionary).get(str(base.id))
			var pool: Array
			if cached_aff is Array:
				pool = (cached_aff as Array).duplicate()
			else:
				var base_roles: Array = base.get("roles", [])
				pool = []
				for a_cand in cfg.affixes:
					if not Array(a_cand.get("exclude_roles", [])).any(func(r_ex): return base_roles.has(r_ex)):
						pool.append(a_cand)
			for i in n_aff:
				if pool.is_empty():
					break
				var a: Dictionary = RngUtils.weighted_pick(rng, pool)
				pool.erase(a)
				if bool(a.get("element_bound", false)) and elem == "":
					continue
				affixes.append(_roll_affix_entry(rng, a, aff_scale))
	var item := {
		"kind": "artifact",
		"base": base.id,
		"grade": int(g.rank),
		"tier": realm_tier,
		"element": elem,
		"attack": float(base.attack) * scale,
		"defense": float(base.defense) * scale,
		"affixes": affixes,
		"owner_id": "",
		"value": maxi(1, round_half_up(float(base.base_value) * float(g.value_mult) * float(tier.value_scale))),
	}
	if int(g.rank) >= 3 and (float(base.get("attack", 0.0)) > 0.0 or float(base.get("defense", 0.0)) > 0.0):
		var mw_art: String = masterwork_authored_art(
			str(base.id), elem, realm_tier, int(g.rank), masterwork_art_tag(item)
		)
		if mw_art != "":
			item["arts"] = [mw_art]
	item["name"] = flavor_name.substr(0, 40) if flavor_name != "" else _artifact_name(base, elem, affixes)
	return item


## Returns the sorted pool of `source == "part_authored"` Combat Art IDs matching [param element]
## (engine or game element id; empty returns all `part_authored` arts; `MP-17`).
func part_authored_pool(element: String = "") -> Array:
	var caches: Dictionary = _caches()
	if element == "":
		return Array(caches.get("authored_all", [])).duplicate()
	var by_elem: Dictionary = caches.get("authored_by_elem", {}) as Dictionary
	var eng: String = str((caches.get("to_engine", {}) as Dictionary).get(element, element))
	var pool: Array = []
	if by_elem.has(eng):
		pool.append_array(by_elem[eng] as Array)
	if eng != "" and by_elem.has(""):
		pool.append_array(by_elem[""] as Array)
	if pool.is_empty():
		return Array(caches.get("authored_all", [])).duplicate()
	pool.sort()
	return pool


## Returns the sorted pool of `source == "part_common"` Combat Art IDs matching [param element]
## (engine or game element id; empty returns all `part_common` arts; FP-52).
func part_common_pool(element: String = "") -> Array:
	var caches: Dictionary = _caches()
	if element == "":
		return Array(caches.get("common_all", [])).duplicate()
	var by_elem: Dictionary = caches.get("common_by_elem", {}) as Dictionary
	var eng: String = str((caches.get("to_engine", {}) as Dictionary).get(element, element))
	var pool: Array = []
	if by_elem.has(eng):
		pool.append_array(by_elem[eng] as Array)
	if eng != "" and by_elem.has(""):
		pool.append_array(by_elem[""] as Array)
	if pool.is_empty():
		return Array(caches.get("common_all", [])).duplicate()
	pool.sort()
	return pool


## Returns the `source` classification (`"part_authored"`, `"part_common"`, etc.) of [param art_id]
## in `combat_library.json`, or `""` if unknown.
func art_source(art_id: String) -> String:
	var caches: Dictionary = _caches()
	var srcs: Dictionary = caches.get("art_sources", {}) as Dictionary
	return str(srcs.get(art_id, ""))


## Returns a duplicate of the `tags` array for [param art_id] in `combat_library.json`,
## or an empty array if unknown.
func art_tags(art_id: String) -> Array:
	var caches: Dictionary = _caches()
	var tags_map: Dictionary = caches.get("art_tags", {}) as Dictionary
	return Array(tags_map.get(art_id, [])).duplicate()


## Canonical deterministic seed tag for rolling a Masterwork Art on [param item].
static func masterwork_art_tag(item: Dictionary) -> String:
	var affixes: Array = Array(item.get("affixes", []))
	var mw_tag: String = "%s:%d:%d:%s:%d" % [
		str(item.get("base", "")),
		int(item.get("tier", 0)),
		int(item.get("grade", 0)),
		str(item.get("element", "")),
		affixes.size()
	]
	if not affixes.is_empty() and affixes[0] is Dictionary:
		mw_tag += ":%s:%.1f" % [
			str((affixes[0] as Dictionary).get("id", "")),
			float((affixes[0] as Dictionary).get("value", 0.0))
		]
	return mw_tag


static func _filter_arts_by_tags(candidates: Array, art_tags: Dictionary, want_tags: Array) -> Array:
	if candidates.is_empty() or want_tags.is_empty():
		return []
	var out: Array = []
	for raw_cid in candidates:
		var cid: String = str(raw_cid)
		var tags: Array = Array(art_tags.get(cid, []))
		for wt in want_tags:
			if tags.has(wt):
				out.append(cid)
				break
	out.sort()
	return out


## Returns the sorted, base-archetype-matched Masterwork Combat Art pool for [param base_id],
## [param element], and [param grade] (`T1-06`). Grade-3 masterworks blend `part_authored` and
## `part_common`; Grade-4+ apex masterworks draw exclusively from `part_authored`. Prefers arts
## matching both element and [constant MASTERWORK_BASE_TAGS], falling back to cross-element
## base-tag matches and finally the full element pool if empty.
func masterwork_art_pool(base_id: String, element: String, grade: int) -> Array:
	if grade < 3:
		return []
	var caches: Dictionary = _caches()
	var art_tags: Dictionary = caches.get("art_tags", {}) as Dictionary
	var elem_pool: Array = part_authored_pool(element)
	if grade == 3:
		for cid in part_common_pool(element):
			if not elem_pool.has(cid):
				elem_pool.append(cid)
		elem_pool.sort()
	var want_tags: Array = Array(MASTERWORK_BASE_TAGS.get(base_id, []))
	if not want_tags.is_empty():
		var matched: Array = _filter_arts_by_tags(elem_pool, art_tags, want_tags)
		if not matched.is_empty():
			return matched
		var all_pool: Array = Array(caches.get("authored_all", [])).duplicate()
		if grade == 3:
			for cid in Array(caches.get("common_all", [])):
				if not all_pool.has(cid):
					all_pool.append(cid)
			all_pool.sort()
		var cross_matched: Array = _filter_arts_by_tags(all_pool, art_tags, want_tags)
		if not cross_matched.is_empty():
			return cross_matched
	return elem_pool


## Deterministically rolls one Combat Art for a Grade-3+ masterwork artifact (`MP-17`, FP-52, `T1-06`)
## using a keyed sub-stream (`0` draws on caller `rng`). Filters by base archetype across all 32
## artifact bases via [method masterwork_art_pool] with safe element-pool fallback.
func masterwork_authored_art(
	base_id: String, element: String, realm_tier: int, grade: int, seed_tag: String = ""
) -> String:
	var pool: Array = masterwork_art_pool(base_id, element, grade)
	if pool.is_empty():
		return ""
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash("mw_art:%s:%s:%d:%d:%s" % [base_id, element, realm_tier, grade, seed_tag])
	return str(pool[r.randi_range(0, pool.size() - 1)])


## Audits [param item]'s `effects` list against `combat_effects.json` (`T1-06`) so `ItemCardView`
## and QA tooling can badge any remaining `not_run` or `lore_only` Named Item effects cleanly.
## Returns `{live: Array[String], not_run: Array[String], lore_only: Array[String], unknown: Array[String]}`.
static func audit_item_effects(gd: GameData, item: Dictionary) -> Dictionary:
	var live: Array[String] = []
	var not_run: Array[String] = []
	var lore_only: Array[String] = []
	var unknown: Array[String] = []
	if gd == null or item.is_empty():
		return {"live": live, "not_run": not_run, "lore_only": lore_only, "unknown": unknown}
	var fx_lib: Dictionary = (
		Dictionary(gd.file("combat_effects").get("effects", {}))
		if (gd.registry != null and gd.registry.has_file("combat_effects"))
		else {}
	)
	for raw_ef in Array(item.get("effects", [])):
		var ef_name: String = str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)
		if ef_name == "":
			continue
		var base_key: String = ef_name.split(" (")[0]
		if not fx_lib.has(base_key):
			unknown.append(ef_name)
			continue
		var ed: Dictionary = fx_lib[base_key] as Dictionary
		if bool(ed.get("lore_only", false)):
			lore_only.append(ef_name)
		elif bool(ed.get("not_run", false)):
			not_run.append(ef_name)
		else:
			live.append(ef_name)
	return {"live": live, "not_run": not_run, "lore_only": lore_only, "unknown": unknown}


## Scans every template in `items_named.json` and returns all entries carrying any `not_run` or
## `lore_only` effect (`[{id, name, not_run, lore_only}]`), sorted ascending by template id.
static func audit_all_named_not_run(gd: GameData) -> Array:
	var out: Array = []
	if gd == null or gd.registry == null or not gd.registry.has_file("items_named"):
		return out
	var named_list: Array = Array(gd.file("items_named").get("named", []))
	for raw_t in named_list:
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var res: Dictionary = audit_item_effects(gd, t)
		var nr: Array = Array(res.get("not_run", []))
		var lo: Array = Array(res.get("lore_only", []))
		if not nr.is_empty() or not lo.is_empty():
			out.append({
				"id": str(t.get("id", "")),
				"name": str(t.get("name", "")),
				"not_run": nr,
				"lore_only": lo,
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	return out


## Rolls [param count] distinct affixes for [param base_id] / [param element] using F4 effective weights
## [param affix_weights] in strict ADR-0002 draw order: eligible affixes (honoring [code]exclude_roles[/code],
## [code]element_bound[/code] when elementless, and [code]weight > 0[/code]) are sorted by [code]id[/code]
## ascending and sampled without replacement (1 [method RngUtils.weighted_index] draw + 1 value draw per slot).
## Applies gentle tier scaling from [method affix_tier_scale] for [param realm_tier].
## Returns fewer than [param count] entries without error if the eligible pool is exhausted.
func roll_weighted_affixes(
	rng: RandomNumberGenerator,
	base_id: String,
	element: String,
	count: int,
	affix_weights: Dictionary,
	realm_tier: int = 0
) -> Array:
	var affixes: Array = []
	if count <= 0:
		return affixes
	var aff_scale: float = affix_tier_scale(realm_tier)
	var base_roles: Array = _gd.artifact_base(base_id).get("roles", [])
	var weighted_pool: Array = []
	for raw_a in _gd.artifacts_file().get("affixes", []):
		var a: Dictionary = raw_a
		if Array(a.get("exclude_roles", [])).any(func(r): return base_roles.has(r)):
			continue
		if bool(a.get("element_bound", false)) and element == "":
			continue
		if float(affix_weights.get(str(a.id), float(a.get("weight", 0.0)))) > 0.0:
			weighted_pool.append(a)
	weighted_pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	for _i in count:
		if weighted_pool.is_empty():
			break
		var weights: Array = []
		for a in weighted_pool:
			weights.append(float(affix_weights.get(str(a.id), float(a.get("weight", 0.0)))))
		var pick_i: int = RngUtils.weighted_index(rng, weights)
		if pick_i < 0:
			break
		var a: Dictionary = weighted_pool[pick_i]
		weighted_pool.remove_at(pick_i)
		affixes.append(_roll_affix_entry(rng, a, aff_scale))
	return affixes


## Recomputes [code]attack[/code], [code]defense[/code], and [code]value[/code] on artifact record [param item]
## from its current [code]base[/code], [code]grade[/code], and [code]tier[/code] (Item Database Formulas D),
## preserving all other fields ([code]origin_market[/code], [code]maker_id[/code], [code]named[/code],
## [code]unique[/code], [code]affixes[/code], [code]modifiers[/code], [code]effects[/code], [code]arts[/code],
## [code]wards[/code], [code]reserve_arts[/code], [code]set_id[/code], [code]bound[/code]) untouched.
## Returns true when recomputed, false if [param item] lacks a valid artifact base.
func recompute_artifact_stats(item: Dictionary) -> bool:
	var raw_base: Variant = item.get("base", null)
	if raw_base == null or str(raw_base) == "":
		return false
	var base: Dictionary = _gd.artifact_base(str(raw_base))
	if base.is_empty():
		return false
	var g: Dictionary = _gd.artifact_grade(int(item.get("grade", 0)))
	var t: Dictionary = _gd.artifact_tier(int(item.get("tier", 0)))
	var scale: float = float(g.get("power_mult", 1.0)) * float(t.get("power_scale", 1.0))
	item["attack"] = float(base.get("attack", 0.0)) * scale
	item["defense"] = float(base.get("defense", 0.0)) * scale
	item["value"] = maxi(
		1,
		round_half_up(
			float(base.get("base_value", 1)) * float(g.get("value_mult", 1.0)) * float(t.get("value_scale", 1.0))
		)
	)
	return true


## Returns true if [param item] is a combat-statted artifact eligible for Rule 7 Tier Raising (Thăng Giai):
## [code]kind == "artifact"[/code] with a valid [code]base[/code] having [code]attack > 0 or defense > 0[/code]
## (strictly excluding 0/0 jewellery such as [code]nhan[/code] / [code]ngoc_boi[/code]).
func is_tier_raise_eligible(item: Dictionary) -> bool:
	if item.is_empty() or str(item.get("kind", "")) != "artifact":
		return false
	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	var base: Dictionary = _gd.artifact_base(base_id) if base_id != "" else {}
	if base.is_empty():
		return false
	return float(base.get("attack", 0.0)) > 0.0 or float(base.get("defense", 0.0)) > 0.0


## Applies player-legal Rule 7 Tier Raising (Thăng Giai) to [param item]: elevates [code]tier[/code] to
## [param target_tier] (clamped to [code][0, min(max_tier, 4)][/code]), sets permanent [code]bound = true[/code],
## recomputes [code]attack[/code]/[code]defense[/code]/[code]value[/code] via [method recompute_artifact_stats],
## and preserves every modifier, effect, art, ward, reserve art, set membership, [code]unique[/code],
## [code]named[/code], [code]origin_market[/code], [code]maker_id[/code], and [code]natal_seasons[/code].
func apply_tier_raise(item: Dictionary, target_tier: int) -> bool:
	if not is_tier_raise_eligible(item):
		return false
	var tiers_arr: Array = Array(_gd.artifacts_file().get("tiers", []))
	var max_t: int = mini(maxi(0, tiers_arr.size() - 1), 4)
	var clamped: int = clampi(target_tier, 0, max_t)
	if clamped <= int(item.get("tier", 0)):
		return false
	item["tier"] = clamped
	item["bound"] = true
	return recompute_artifact_stats(item)


## A named artifact from its template (Item Database rule 20): the base's numbers at the template's fixed grade and
## [param realm_tier], with the authored modifiers, Effects and arts and no rolled affixes. Returns {} when the
## template is unknown or, for a unique template, while [method named_available] says no.
func named_artifact(named_id: String, realm_tier: int, db: WorldDB = null, year: int = 0) -> Dictionary:
	var t: Dictionary = _gd.named_item(named_id)
	if t.is_empty() or not named_available(db, named_id, year):
		return {}
	var base: Dictionary = _gd.artifact_base(str(t.base))
	var g: Dictionary = _gd.artifact_grade(int(t.grade))
	var tier: Dictionary = _gd.artifact_tier(realm_tier)
	var scale: float = float(g.power_mult) * float(tier.power_scale)
	return {
		"kind": "artifact",
		"named": named_id,
		"unique": is_unique(named_id),
		"name": str(t.name),
		"base": str(t.base),
		"grade": int(g.rank),
		"tier": realm_tier,
		"element": str(t.get("element", "")),
		"attack": float(base.get("attack", 0.0)) * scale,
		"defense": float(base.get("defense", 0.0)) * scale,
		"affixes": [],
		"modifiers": Array(t.get("modifiers", [])).duplicate(true),
		"effects": Array(t.get("effects", [])).duplicate(),
		"arts": Array(t.get("arts", [])).map(func(a): return a.id),
		"wards": Array(t.get("wards", [])).map(func(a): return a.id),
		"reserve_arts": Array(t.get("reserve_arts", [])).map(func(a): return a.id),
		"owner_id": "",
		"value":
		maxi(1, round_half_up(float(base.get("base_value", 1)) * float(g.value_mult) * float(tier.value_scale))),
	}


## Whether a named template is unique: marked `unique` (a signature item, rule 20f), or its rarity (artifact grade +
## `rarity_offset`) at or above `unique_rarity_min`.
func is_unique(named_id: String) -> bool:
	var t: Dictionary = _gd.named_item(named_id)
	if bool(t.get("unique", false)):
		return true
	var cfg: Dictionary = _gd.artifacts_file().named
	return int(t.get("grade", 0)) + int(cfg.rarity_offset) >= int(cfg.unique_rarity_min)


## Stateless pure read-only localized item/artifact/beast-drop display name resolver.
## Guarantees ZERO English words leak into Vietnamese (`vi`) artifact, relic, blueprint,
## manual, or beast-drop names across chronicles, biographies, and ledgers (`Backlog #14`).
## Resolution order:
## 1. `name_parts` dict -> `ProseComposer._resolve_name_parts(...)` in target locale.
## 2. `named_key` / `item.named` -> `items_named` l10n overlay (`assets/data/l10n/{vi,en}/items_named.json`).
## 3. `template` + `kind` -> matching `items_*.json` l10n overlay.
## 4. In `vi`: strips bilingual `"English (Vietnamese)"` parentheticals to pure Vietnamese,
##    reverse-matches `en/items_named.json` English titles (e.g. `"Hide of the Thạch Khẩu Tiger"` ->
##    `"Thạch Khẩu Hổ Bì Giáp"`), and translates procedural English beast-drop & artifact terms.
static func localize_item_name(
	item_or_name: Variant,
	loc: Variant = null,
	locale_override: String = "",
	named_key: String = "",
	db: WorldDB = null
) -> String:
	var raw_name: String = ""
	var eff_named: String = named_key.strip_edges()
	var item_id: String = ""
	var item_kind: String = ""
	var item_tpl: String = ""
	var name_parts: Dictionary = {}

	if item_or_name is Dictionary:
		var it: Dictionary = item_or_name as Dictionary
		raw_name = str(it.get("name", "")).strip_edges()
		if eff_named == "":
			eff_named = str(it.get("named", it.get("named_key", ""))).strip_edges()
		item_id = str(it.get("id", it.get("item_id", ""))).strip_edges()
		item_kind = str(it.get("kind", "")).strip_edges().to_lower()
		item_tpl = str(it.get("template", "")).strip_edges()
		if it.get("name_parts") is Dictionary:
			name_parts = it["name_parts"] as Dictionary
	else:
		raw_name = str(item_or_name).strip_edges()

	if db != null and item_id != "" and (eff_named == "" or name_parts.is_empty() or raw_name == ""):
		var rec: Dictionary = db.peek_record("items", item_id)
		if not rec.is_empty():
			if raw_name == "":
				raw_name = str(rec.get("name", "")).strip_edges()
			if eff_named == "":
				eff_named = str(rec.get("named", rec.get("named_key", ""))).strip_edges()
			if item_kind == "":
				item_kind = str(rec.get("kind", "")).strip_edges().to_lower()
			if item_tpl == "":
				item_tpl = str(rec.get("template", "")).strip_edges()
			if name_parts.is_empty() and rec.get("name_parts") is Dictionary:
				name_parts = rec["name_parts"] as Dictionary

	var loc_obj: Object = loc as Object if (loc != null and loc is Object) else null
	var eff_locale: String = locale_override.strip_edges().to_lower()
	if eff_locale == "":
		if loc_obj != null and loc_obj.has_method(&"active_locale"):
			eff_locale = str(loc_obj.call(&"active_locale")).strip_edges().to_lower()
		else:
			eff_locale = TranslationServer.get_locale().strip_edges().to_lower()
	var is_vi: bool = eff_locale.begins_with("vi")
	var backing_loc: String = "vi" if is_vi else "en"

	# 1. Forged signature `name_parts` take highest priority.
	if not name_parts.is_empty():
		var prose_doc: Dictionary = ProseComposer._load_bank_doc(loc_obj, backing_loc)
		var prose_recs: Dictionary = prose_doc.get("records", {}) as Dictionary if prose_doc.get("records") is Dictionary else {}
		if not prose_recs.is_empty():
			var np_resolved: String = ProseComposer._resolve_name_parts(prose_recs, name_parts)
			if np_resolved != "":
				return np_resolved

	# 1b. In EN, localize untranslated Sino-Vietnamese named-item prefixes cleanly while keeping VI intact.
	if not is_vi:
		var en_fixed: String = _localize_en_sino_prefix_item(eff_named, raw_name)
		if en_fixed != "":
			if item_kind == "artifact_blueprint" and not en_fixed.ends_with("Blueprint"):
				return "%s Blueprint" % en_fixed
			return en_fixed

	# Fast zero-I/O path for already-clean names in hot queries (e.g., map_lens_data < 5 ms cold):
	# - In EN: if `raw_name` is already non-empty and has no bilingual parenthetical "(...)", return it directly.
	# - In VI: if `raw_name` is non-empty, has no "(", no Blueprint suffix, and contains zero English item words,
	#          it is already pure Vietnamese — skip loading 180 KB `items_named.json` from disk!
	if raw_name != "" and not raw_name.contains("("):
		if not is_vi:
			if item_kind != "artifact_blueprint" or raw_name.ends_with("Blueprint"):
				return raw_name
		elif not _contains_english_item_word(raw_name):
			return raw_name

	# 2. Named item overlay (`assets/data/l10n/{vi,en}/items_named.json`) has 754/754 pure VI names!
	if eff_named != "":
		var named_hit: String = _lookup_item_overlay_name(loc_obj, "items_named", eff_named, backing_loc)
		if named_hit != "":
			if item_kind == "artifact_blueprint":
				return ("%s Đồ Phổ" % named_hit) if is_vi else ("%s Blueprint" % named_hit)
			return named_hit

	# 3. Template overlay lookup for blueprints, treasures, herbs, materials, recipes.
	if item_tpl != "":
		if item_kind == "artifact_blueprint":
			var bp_hit: String = _lookup_item_overlay_name(loc_obj, "items_named", item_tpl, backing_loc)
			if bp_hit != "":
				return ("%s Đồ Phổ" % bp_hit) if is_vi else ("%s Blueprint" % bp_hit)
		var domain_map := {
			"treasure": "items_treasures",
			"material": "items_materials",
			"herb": "items_herbs",
			"pill": "items_recipes",
		}
		if domain_map.has(item_kind):
			var tpl_hit: String = _lookup_item_overlay_name(loc_obj, str(domain_map[item_kind]), item_tpl, backing_loc)
			if tpl_hit != "":
				return tpl_hit

	if raw_name == "":
		return ""

	if not is_vi:
		return raw_name

	# 4. Vietnamese cleanup & translation for any raw English or bilingual item/beast-drop string.
	# 4a. Blueprint / manual bilingual suffixes.
	if raw_name.ends_with(" Blueprint (Đồ Phổ)"):
		var base_bp: String = raw_name.substr(0, raw_name.length() - " Blueprint (Đồ Phổ)".length()).strip_edges()
		return "%s Đồ Phổ" % localize_item_name(base_bp, loc_obj, "vi", "", db)
	if raw_name.ends_with(" Blueprint"):
		var base_bp2: String = raw_name.substr(0, raw_name.length() - " Blueprint".length()).strip_edges()
		return "%s Đồ Phổ" % localize_item_name(base_bp2, loc_obj, "vi", "", db)

	# 4b. Bilingual `"English Name (Vietnamese Name)"` -> extract Vietnamese name cleanly.
	var paren_open: int = raw_name.find("(")
	var paren_close: int = raw_name.rfind(")")
	if paren_open > 0 and paren_close > paren_open + 1:
		var prefix_part: String = raw_name.substr(0, paren_open).strip_edges()
		var inner_part: String = raw_name.substr(paren_open + 1, paren_close - paren_open - 1).strip_edges()
		if inner_part != "" and _contains_english_item_word(prefix_part) and not _contains_english_item_word(inner_part):
			return inner_part

	# 4c. Reverse lookup against `en/items_named.json` (catches `"Hide of the Thạch Khẩu Tiger"` -> `"Thạch Khẩu Hổ Bì Giáp"`).
	var rev_vi: String = _reverse_lookup_named_item_vi(loc_obj, raw_name)
	if rev_vi != "":
		return rev_vi

	# 4d. Procedural English beast-drop & artifact translator (`"Hide of the X Tiger"` -> `"Da Hổ X"`, etc.).
	if _contains_english_item_word(raw_name):
		return _translate_english_item_name_to_vi(raw_name)
	return raw_name


## EN-only overrides for named items whose EN overlay title retained untranslated Sino-Vietnamese
## material/color/descriptor prefixes (while keeping VI parentheticals and VI locale intact).
const _EN_NAMED_ITEM_PREFIX_OVERRIDES := {
	"ml-lam-ngoc-chip": "Azure Jade Pendant (Lam Ngọc Bội)",
	"lh-vo-dinh-tally": "Unfixed Tally (Vô Định Trù)",
	"s2c-d1-hao-nguyet-silver-mirror": "Bright-Moon Silver Mirror (Hạo Nguyệt Ngân Kính)",
	"hd-phi-hong": "Flying Red Sword (Phi Hồng Kiếm)",
	"lh-thanh-suong": "Blue Frost Sword (Thanh Sương Kiếm)",
	"lh-tu-dien": "Purple Lightning Sword (Tử Điện Kiếm)",
	"tvl-night-far-gone": "Late-Night Sword (Dạ Lan Kiếm)",
	"lh-dao-sa-ferry-coat": "Peach-Sand Ferry Coat (Đào Sa Độ Y)",
	"lh-dao-sa-nail-needles": "Peach-Sand Nail Needles (Đào Sa Đinh Châm)",
	"ls-thu-am-goat-bell": "Tree-Shade Goat Bell (Thụ Âm Dương Linh)",
}

const _EN_RAW_ITEM_PREFIX_OVERRIDES := {
	"lam ngọc jade chip (lam ngọc bội)": "Azure Jade Pendant (Lam Ngọc Bội)",
	"lam ngọc jade chip": "Azure Jade Pendant",
	"vô định tally (vô định trù)": "Unfixed Tally (Vô Định Trù)",
	"vô định tally": "Unfixed Tally",
	"hạo nguyệt silver moon-mirror (hạo nguyệt ngân kính)": "Bright-Moon Silver Mirror (Hạo Nguyệt Ngân Kính)",
	"hạo nguyệt silver moon-mirror": "Bright-Moon Silver Mirror",
	"phi hồng, flying red (phi hồng kiếm)": "Flying Red Sword (Phi Hồng Kiếm)",
	"thanh sương, blue frost (thanh sương kiếm)": "Blue Frost Sword (Thanh Sương Kiếm)",
	"tử điện, purple lightning (tử điện kiếm)": "Purple Lightning Sword (Tử Điện Kiếm)",
	"dạ lan, the sword of the late night (dạ lan kiếm)": "Late-Night Sword (Dạ Lan Kiếm)",
	"đào sa ferry coat (đào sa độ y)": "Peach-Sand Ferry Coat (Đào Sa Độ Y)",
	"đào sa nail needles (đào sa đinh châm)": "Peach-Sand Nail Needles (Đào Sa Đinh Châm)",
	"thụ âm goat bell (thụ âm dương linh)": "Tree-Shade Goat Bell (Thụ Âm Dương Linh)",
}


static func _localize_en_sino_prefix_item(eff_named: String, raw_name: String) -> String:
	if eff_named != "" and _EN_NAMED_ITEM_PREFIX_OVERRIDES.has(eff_named):
		return str(_EN_NAMED_ITEM_PREFIX_OVERRIDES[eff_named])
	var raw_low: String = raw_name.strip_edges().to_lower()
	if raw_low != "" and _EN_RAW_ITEM_PREFIX_OVERRIDES.has(raw_low):
		return str(_EN_RAW_ITEM_PREFIX_OVERRIDES[raw_low])
	return ""


static func _lookup_item_overlay_name(
	loc_obj: Object, domain: String, rec_id: String, backing_loc: String
) -> String:
	if rec_id == "" or domain == "":
		return ""
	if loc_obj != null and loc_obj.has_method(&"load_overlay_document"):
		var doc_v: Variant = loc_obj.call(&"load_overlay_document", domain, backing_loc)
		if doc_v is Dictionary:
			var recs_v: Variant = (doc_v as Dictionary).get("records", null)
			if recs_v is Dictionary and (recs_v as Dictionary).has(rec_id):
				var r_v: Variant = (recs_v as Dictionary)[rec_id]
				if r_v is Dictionary:
					var nm: String = str((r_v as Dictionary).get("name", "")).strip_edges()
					if nm != "" and not nm.begins_with("[MISSING:"):
						return nm
	var ckey: String = "%s|%s" % [backing_loc, domain]
	_cache_mutex.lock()
	var cached_recs: Variant = _l10n_overlay_cache.get(ckey, null)
	_cache_mutex.unlock()
	if cached_recs is Dictionary:
		var cr: Dictionary = cached_recs as Dictionary
		if cr.has(rec_id) and cr[rec_id] is Dictionary:
			return str((cr[rec_id] as Dictionary).get("name", "")).strip_edges()
		return ""
	var path: String = "res://assets/data/l10n/%s/%s.json" % [backing_loc, domain]
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
			var recs2: Dictionary = (parsed as Dictionary)["records"] as Dictionary
			_cache_mutex.lock()
			_l10n_overlay_cache[ckey] = recs2
			_cache_mutex.unlock()
			if recs2.has(rec_id) and recs2[rec_id] is Dictionary:
				var nm2: String = str((recs2[rec_id] as Dictionary).get("name", "")).strip_edges()
				if nm2 != "":
					return nm2
	return ""


static func _reverse_lookup_named_item_vi(loc_obj: Object, raw_en: String) -> String:
	var needle: String = raw_en.strip_edges().to_lower()
	if needle == "":
		return ""
	_cache_mutex.lock()
	var rev_v: Variant = _l10n_overlay_cache.get("_rev_named_vi", null)
	_cache_mutex.unlock()
	if rev_v is Dictionary:
		return str((rev_v as Dictionary).get(needle, ""))
	var en_recs: Dictionary = {}
	var vi_recs: Dictionary = {}
	if loc_obj != null and loc_obj.has_method(&"load_overlay_document"):
		var ed: Variant = loc_obj.call(&"load_overlay_document", "items_named", "en")
		var vd: Variant = loc_obj.call(&"load_overlay_document", "items_named", "vi")
		if ed is Dictionary and (ed as Dictionary).get("records") is Dictionary:
			en_recs = (ed as Dictionary)["records"] as Dictionary
		if vd is Dictionary and (vd as Dictionary).get("records") is Dictionary:
			vi_recs = (vd as Dictionary)["records"] as Dictionary
	if en_recs.is_empty():
		var ep: String = "res://assets/data/l10n/en/items_named.json"
		if FileAccess.file_exists(ep):
			var pe: Variant = JSON.parse_string(FileAccess.get_file_as_string(ep))
			if pe is Dictionary and (pe as Dictionary).get("records") is Dictionary:
				en_recs = (pe as Dictionary)["records"] as Dictionary
	if vi_recs.is_empty():
		var vp: String = "res://assets/data/l10n/vi/items_named.json"
		if FileAccess.file_exists(vp):
			var pv: Variant = JSON.parse_string(FileAccess.get_file_as_string(vp))
			if pv is Dictionary and (pv as Dictionary).get("records") is Dictionary:
				vi_recs = (pv as Dictionary)["records"] as Dictionary
	if en_recs.is_empty() or vi_recs.is_empty():
		return ""
	var rev_map: Dictionary = {}
	for nid in en_recs:
		var rec_v: Variant = en_recs[nid]
		if not (rec_v is Dictionary):
			continue
		var en_nm: String = str((rec_v as Dictionary).get("name", "")).strip_edges().to_lower()
		if en_nm == "":
			continue
		var vr: Variant = vi_recs.get(nid, null)
		if not (vr is Dictionary):
			continue
		var vnm: String = str((vr as Dictionary).get("name", "")).strip_edges()
		if vnm == "":
			continue
		rev_map[en_nm] = vnm
		var pi: int = en_nm.find(" (")
		if pi > 0:
			var en_head: String = en_nm.substr(0, pi).strip_edges()
			if en_head != "" and not rev_map.has(en_head):
				rev_map[en_head] = vnm
	_cache_mutex.lock()
	_l10n_overlay_cache["_rev_named_vi"] = rev_map
	_cache_mutex.unlock()
	return str(rev_map.get(needle, ""))


const _EN_ITEM_PROBE_WORDS := {
	"of": true, "the": true, "hide": true, "pelt": true, "fang": true, "fangs": true,
	"claw": true, "claws": true, "horn": true, "horns": true, "scale": true, "scales": true,
	"core": true, "bone": true, "bones": true, "feather": true, "plume": true, "wing": true,
	"blood": true, "heart": true, "eye": true, "tail": true, "shell": true, "carapace": true,
	"venom": true, "silk": true, "tusk": true, "skull": true, "tooth": true, "mane": true,
	"tiger": true, "dragon": true, "phoenix": true, "wolf": true, "bear": true, "serpent": true,
	"snake": true, "crane": true, "fox": true, "hawk": true, "eagle": true, "lion": true,
	"boar": true, "ape": true, "tortoise": true, "turtle": true, "stag": true, "deer": true,
	"leopard": true, "lynx": true, "crow": true, "raven": true, "spider": true, "scorpion": true,
	"toad": true, "beast": true, "sword": true, "blade": true, "spear": true, "halberd": true,
	"staff": true, "bow": true, "fan": true, "bell": true, "mirror": true, "seal": true,
	"cauldron": true, "furnace": true, "banner": true, "flag": true, "cloak": true, "robe": true,
	"mantle": true, "armor": true, "armour": true, "shield": true, "ring": true, "pendant": true,
	"lamp": true, "lantern": true, "flute": true, "zither": true, "brush": true, "orb": true,
	"pearl": true, "pagoda": true, "gourd": true, "talisman": true, "scroll": true,
	"manual": true, "scripture": true, "blueprint": true, "relic": true, "artifact": true,
	"spirit": true, "ancient": true, "crimson": true, "azure": true, "jade": true,
	"iron": true, "golden": true, "silver": true, "obsidian": true, "frost": true,
	"flame": true, "thunder": true, "shadow": true, "celestial": true, "void": true,
	"flying": true, "returning": true, "storage": true,
	"starfall": true, "starlight": true, "radiant": true, "gilded": true, "misty": true,
	"moonlit": true, "lotus": true, "river": true, "mountain": true, "gale": true,
	"pine": true, "plum": true, "bronze": true, "crystal": true, "amber": true,
	"cinnabar": true, "coral": true, "palm": true, "canon": true, "breath": true,
	"sutra": true, "dao": true, "mantra": true, "soul": true, "method": true,
	"fist": true, "sabre": true, "form": true, "mind": true, "codex": true,
}

const _EN_PART_OF_VI := {
	"hide": "Da", "pelt": "Bộ Da", "fang": "Nanh", "fangs": "Nanh",
	"claw": "Vuốt", "claws": "Vuốt", "horn": "Sừng", "horns": "Sừng",
	"scale": "Vảy", "scales": "Vảy", "core": "Nội Đan", "inner core": "Nội Đan",
	"beast core": "Yêu Đan", "spirit core": "Linh Đan", "bone": "Yêu Cốt", "bones": "Yêu Cốt",
	"feather": "Linh Vũ", "plume": "Linh Vũ", "wing": "Yêu Dực", "blood": "Tinh Huyết",
	"heart": "Tâm Hạch", "eye": "Yêu Nhãn", "tail": "Yêu Vĩ", "shell": "Giáp Xác",
	"carapace": "Giáp Xác", "venom": "Độc Dịch", "silk": "Yêu Ty", "tusk": "Ngà",
	"skull": "Cốt Thủ", "tooth": "Răng", "mane": "Bờm",
	"sword": "Kiếm", "blade": "Đao", "spear": "Thương", "bell": "Chung", "mirror": "Kính",
	"seal": "Ấn", "ring": "Giới", "pendant": "Bội", "cloak": "Bào", "armor": "Giáp",
	"armour": "Giáp", "banner": "Kỳ", "cauldron": "Đỉnh", "lamp": "Đăng", "orb": "Châu",
	"relic": "Cổ Bảo", "artifact": "Pháp Bảo",
}

const _EN_BEAST_NOUN_VI := {
	"tiger": "Hổ", "dragon": "Long", "phoenix": "Phượng", "wolf": "Lang", "bear": "Hùng",
	"serpent": "Xà", "snake": "Xà", "crane": "Hạc", "fox": "Hồ", "hawk": "Ưng",
	"eagle": "Điêu", "lion": "Sư", "boar": "Trư", "ape": "Viên", "tortoise": "Quy",
	"turtle": "Quy", "stag": "Lộc", "deer": "Lộc", "leopard": "Báo", "lynx": "Miêu",
	"crow": "Nha", "raven": "Nha", "spider": "Chu", "scorpion": "Hạt", "toad": "Thiềm",
	"bat": "Bức", "whale": "Kình", "beast": "Yêu Thú",
}

const _EN_WORD_TO_VI := {
	"spirit": "Linh", "ancient": "Cổ", "crimson": "Xích", "azure": "Thanh", "jade": "Ngọc",
	"iron": "Huyền Thiết", "gold": "Kim", "golden": "Kim", "silver": "Ngân",
	"obsidian": "Hắc Diệu", "emerald": "Bích", "scarlet": "Chu Hồng", "celestial": "Tiên",
	"void": "Hư Không", "star": "Tinh", "moon": "Nguyệt", "sun": "Nhật", "cloud": "Vân",
	"wind": "Phong", "storm": "Phong Lôi", "frost": "Hàn Băng", "ice": "Băng",
	"flame": "Xích Diễm", "fire": "Hỏa", "thunder": "Lôi", "lightning": "Lôi",
	"shadow": "Ám Ảnh", "blood": "Huyết", "flying": "Phi", "returning": "Hồi",
	"sword": "Kiếm", "blade": "Đao", "spear": "Thương", "halberd": "Kích", "staff": "Côn",
	"bow": "Cung", "fan": "Phiến", "bell": "Chung", "mirror": "Kính", "seal": "Ấn",
	"cauldron": "Đỉnh", "furnace": "Lô", "banner": "Kỳ", "flag": "Kỳ", "cloak": "Bào",
	"robe": "Đạo Bào", "mantle": "Bào", "armor": "Giáp", "armour": "Giáp", "shield": "Thuẫn",
	"ring": "Giới", "pendant": "Bội", "lamp": "Đăng", "lantern": "Đăng", "flute": "Địch",
	"zither": "Cầm", "brush": "Bút", "orb": "Châu", "pearl": "Châu", "pagoda": "Tháp",
	"gourd": "Hồ Lô", "talisman": "Phù", "scroll": "Quyển", "manual": "Bí Tịch",
	"scripture": "Chân Kinh", "blueprint": "Đồ Phổ", "relic": "Cổ Bảo", "artifact": "Pháp Bảo",
	"hide": "Da", "pelt": "Bộ Da", "fang": "Nanh", "fangs": "Nanh", "claw": "Vuốt",
	"claws": "Vuốt", "horn": "Sừng", "horns": "Sừng", "scale": "Vảy", "scales": "Vảy",
	"core": "Nội Đan", "bone": "Yêu Cốt", "bones": "Yêu Cốt", "feather": "Linh Vũ",
	"plume": "Linh Vũ", "wing": "Yêu Dực", "heart": "Tâm Hạch", "eye": "Yêu Nhãn",
	"tail": "Yêu Vĩ", "shell": "Giáp Xác", "carapace": "Giáp Xác", "venom": "Độc Dịch",
	"silk": "Yêu Ty", "tusk": "Ngà", "skull": "Cốt Thủ", "storage": "Trữ Vật",
	"starfall": "Tinh Vẫn", "starlight": "Tinh Quang", "radiant": "Quang Hoa",
	"gilded": "Lưu Kim", "misty": "Vân Vụ", "moonlit": "Nguyệt Hoa",
	"lotus": "Thanh Liên", "river": "Trường Giang", "mountain": "Sơn Nhạc",
	"gale": "Cuồng Phong", "pine": "Thanh Tùng", "plum": "Hàn Mai",
	"bronze": "Thanh Đồng", "crystal": "Thủy Tinh", "amber": "Hổ Phách",
	"cinnabar": "Chu Sa", "coral": "San Hô", "palm": "Chưởng", "canon": "Điển",
	"breath": "Tức", "sutra": "Kinh", "dao": "Đạo", "mantra": "Chú",
	"soul": "Hồn", "method": "Pháp", "fist": "Quyền", "sabre": "Đao",
	"form": "Thức", "mind": "Tâm", "codex": "Lục",
}


static func _contains_english_item_word(s: String) -> bool:
	var cleaned: String = s.replace("-", " ").replace("'", " ").replace(",", " ").replace(".", " ").replace("(", " ").replace(")", " ")
	for w in cleaned.split(" ", false):
		if _EN_ITEM_PROBE_WORDS.has(str(w).to_lower()):
			return true
	return false


static func _translate_english_item_name_to_vi(raw: String) -> String:
	var s: String = raw.strip_edges()
	var low: String = s.to_lower()
	# Pattern 1: "<Part> of the <Place/Adj> <Beast>" -> "<Part_VI> <Beast_VI> <Place/Adj>"
	# e.g. "Hide of the Thạch Khẩu Tiger" -> "Da Hổ Thạch Khẩu"
	var of_idx: int = low.find(" of the ")
	var of_len: int = 8
	if of_idx < 0:
		of_idx = low.find(" of ")
		of_len = 4
	if of_idx > 0:
		var head_raw: String = s.substr(0, of_idx).strip_edges()
		var tail_raw: String = s.substr(of_idx + of_len).strip_edges()
		var head_low: String = head_raw.to_lower()
		var part_vi: String = str(_EN_PART_OF_VI.get(head_low, _translate_words_to_vi(head_raw)))
		var tail_words: PackedStringArray = tail_raw.split(" ", false)
		if tail_words.size() >= 2:
			var last_w: String = str(tail_words[tail_words.size() - 1]).to_lower()
			if _EN_BEAST_NOUN_VI.has(last_w):
				var beast_vi: String = str(_EN_BEAST_NOUN_VI[last_w])
				var rest_arr: PackedStringArray = PackedStringArray()
				for i in range(tail_words.size() - 1):
					var tw: String = str(tail_words[i])
					var tw_low: String = tw.to_lower()
					if tw_low == "the" or tw_low == "a" or tw_low == "an":
						continue
					rest_arr.append(str(_EN_WORD_TO_VI.get(tw_low, tw)))
				var rest_str: String = " ".join(rest_arr).strip_edges()
				return ("%s %s %s" % [part_vi, beast_vi, rest_str]).strip_edges()
		var tail_vi: String = _translate_words_to_vi(tail_raw)
		return ("%s %s" % [part_vi, tail_vi]).strip_edges()
	return _translate_words_to_vi(s)


static func _translate_words_to_vi(phrase: String) -> String:
	var words: PackedStringArray = phrase.replace("-", " ").split(" ", false)
	var out: PackedStringArray = PackedStringArray()
	for w in words:
		var ws: String = str(w).strip_edges()
		var wl: String = ws.to_lower()
		if wl == "the" or wl == "of" or wl == "a" or wl == "an" or wl == "and":
			continue
		if _EN_BEAST_NOUN_VI.has(wl):
			out.append(str(_EN_BEAST_NOUN_VI[wl]))
		elif _EN_WORD_TO_VI.has(wl):
			out.append(str(_EN_WORD_TO_VI[wl]))
		else:
			out.append(ws)
	return " ".join(out).strip_edges()


## Returns true if [param item] is a legendary or unique artifact eligible for `WorldLedgers`
## provenance tracking (`ADR-0017` Story 1.2).
static func is_legendary_or_unique(item: Dictionary) -> bool:
	if item.is_empty():
		return false
	return bool(item.get("unique", false)) or bool(item.get("legendary", false))


## Records a provenance event (`forged|claimed|inherited|looted|lost|transferred`) into `WorldLedgers`
## for a legendary/unique (or already ledger-tracked) artifact, marks `has_ledger_or_biography_milestone`
## via `db.set_person_flag_raw()`, and emits the corresponding Auto-Pause chronicle event
## (`artifact_forged`, `artifact_claimed`, `artifact_looted`, `artifact_transferred`) when [param emit_event] is true.
## Returns `{recorded: bool, event_id: String, entry: Dictionary}`.
static func record_provenance(
	db: WorldDB,
	item_id: String,
	action: String,
	year: int,
	season: int = 0,
	opts: Dictionary = {},
	emit_event: bool = true,
	gd: GameData = null
) -> Dictionary:
	var empty_out := {"recorded": false, "event_id": "", "entry": {}}
	if db == null:
		return empty_out
	var iid: String = item_id.strip_edges()
	if iid == "":
		return empty_out
	var item: Dictionary = db.peek_record("items", iid)
	if item.is_empty() and opts.get("item") is Dictionary:
		item = opts["item"] as Dictionary
	var already_tracked: bool = false
	var led_peek: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if not led_peek.is_empty() and led_peek.get("artifacts") is Dictionary:
		already_tracked = (led_peek["artifacts"] as Dictionary).has(iid)
	if not bool(opts.get("force", false)) and not already_tracked and not is_legendary_or_unique(item):
		return empty_out

	var act_norm: String = action.strip_edges().to_lower()
	if not (act_norm in WorldLedgers.VALID_ARTIFACT_ACTIONS):
		act_norm = "transferred"
	var person_id: String = str(opts.get("person_id", opts.get("holder_id", ""))).strip_edges()
	var from_pid: String = str(opts.get("from_person_id", "")).strip_edges()
	var sect_id: String = str(opts.get("sect_id", "")).strip_edges()
	var place_id: String = str(opts.get("place_id", "")).strip_edges()
	if place_id == "" and person_id != "" and db.has_record("people", person_id):
		place_id = str(db.table_view("people").get(person_id, {}).get("location_id", "")).strip_edges()
	var item_name: String = str(opts.get("item_name", item.get("name", iid)))
	var named_key: String = str(opts.get("named_key", item.get("named", ""))).strip_edges()
	var cause_ref: String = str(opts.get("cause_ref", "")).strip_edges()
	var note: String = str(opts.get("note", ""))

	var gd_eff: GameData = gd
	if gd_eff == null and opts.get("gd", null) is GameData:
		gd_eff = opts["gd"] as GameData
	var max_prov: int = WorldLedgers.MAX_PROVENANCE_PER_ITEM
	if gd_eff != null:
		var obs_caps: Variant = gd_eff.observer_mode().get("caps", null)
		if obs_caps is Dictionary and (obs_caps as Dictionary).has("max_provenance_per_item"):
			max_prov = maxi(
				1, int((obs_caps as Dictionary).get("max_provenance_per_item", WorldLedgers.MAX_PROVENANCE_PER_ITEM))
			)
	elif opts.has("max_provenance_per_item"):
		max_prov = maxi(1, int(opts.get("max_provenance_per_item", WorldLedgers.MAX_PROVENANCE_PER_ITEM)))

	var entry: Dictionary = WorldLedgers.record_artifact_event(db, iid, {
		"kind": act_norm,
		"year": year,
		"season": season,
		"named_key": named_key,
		"item_name": item_name,
		"name_han": str(opts.get("name_han", item.get("name_han", ""))),
		"item_kind": str(opts.get("item_kind", item.get("kind", "artifact"))),
		"person_id": person_id,
		"from_person_id": from_pid,
		"sect_id": sect_id,
		"place_id": place_id,
		"cause_ref": cause_ref,
		"note": note,
		"source_id": str(opts.get("source_id", "")),
	}, max_prov)
	if person_id != "" and db.has_record("people", person_id):
		db.set_person_flag_raw(person_id, "has_ledger_or_biography_milestone", true)
	if from_pid != "" and db.has_record("people", from_pid):
		db.set_person_flag_raw(from_pid, "has_ledger_or_biography_milestone", true)

	var ev_id: String = ""
	if emit_event:
		var ev_type: String = ""
		match act_norm:
			"forged":
				ev_type = "artifact_forged"
			"claimed":
				ev_type = "artifact_claimed"
			"looted":
				ev_type = "artifact_looted"
			"inherited", "transferred":
				ev_type = "artifact_transferred"
			"auctioned", "lost", "found", "awakened", "shattered":
				ev_type = "artifact_" + act_norm
		if ev_type != "":
			var ppl: Array = []
			if person_id != "":
				ppl.append(person_id)
			if from_pid != "" and not ppl.has(from_pid):
				ppl.append(from_pid)
			var pls: Array = [place_id] if place_id != "" else []
			var holder_name: String = str(entry.get("person_name", person_id)).strip_edges()
			var from_name: String = str(entry.get("from_person_name", from_pid)).strip_edges()
			var place_name: String = str(entry.get("place_name", place_id)).strip_edges()
			var ev_text_key: String = "history." + ev_type
			match ev_type:
				"artifact_forged":
					ev_text_key = "history.artifact_forged" if holder_name != "" else "history.artifact_forged_anon"
				"artifact_claimed":
					ev_text_key = "history.artifact_claimed" if holder_name != "" else "history.artifact_claimed_anon"
				"artifact_looted":
					ev_text_key = (
						"history.artifact_looted"
						if (holder_name != "" and from_name != "")
						else "history.artifact_looted_anon"
					)
				"artifact_transferred":
					if holder_name != "" and from_name != "":
						ev_text_key = "history.artifact_transferred"
					elif holder_name != "":
						ev_text_key = "history.artifact_inherited"
					else:
						ev_text_key = "history.artifact_transferred_anon"
				"artifact_auctioned":
					ev_text_key = "history.artifact_auctioned" if holder_name != "" else "history.artifact_auctioned_anon"
				"artifact_found":
					ev_text_key = "history.artifact_found" if holder_name != "" else "history.artifact_found_anon"
				"artifact_awakened":
					ev_text_key = "history.artifact_awakened" if holder_name != "" else "history.artifact_awakened_anon"
				"artifact_lost", "artifact_shattered":
					ev_text_key = "history." + ev_type
			var tparams := {
				"year": year,
				"season": season,
				"item": item_name,
				"item_id": iid,
				"named_key": named_key,
				"action": act_norm,
				"actor": holder_name,
				"actor_id": person_id,
				"from": from_name,
				"from_id": from_pid,
				"place": place_name,
				"place_id": place_id,
			}
			var ev_data := {
				"item_id": iid,
				"named_key": named_key,
				"item_name": item_name,
				"action": act_norm,
				"person_id": person_id,
				"from_person_id": from_pid,
				"place_id": place_id,
				"year": year,
				"season": season,
				"news": true,
				"newsworthy": true,
				"text_key": ev_text_key,
				"text_params": tparams,
			}
			if cause_ref != "":
				ev_data["cause_ref"] = cause_ref
			ev_id = db.log_event(year, season, ev_type, "", ppl, pls, [iid], ev_data)
	return {"recorded": not entry.is_empty(), "event_id": ev_id, "entry": entry}


## Forges a named artifact into [param db], assigns optional [code]owner_id[/code], and records
## its `"forged"` provenance in `WorldLedgers` (plus `"claimed"` when `opts.also_claim == true`).
## Returns the created item id, or `""` if unavailable.
func forge_named_artifact(
	db: WorldDB, named_id: String, realm_tier: int, year: int, season: int = 0, opts: Dictionary = {}
) -> String:
	if db == null:
		return ""
	var art: Dictionary = named_artifact(named_id, realm_tier, db, year)
	if art.is_empty():
		return ""
	var owner_id: String = str(opts.get("owner_id", "")).strip_edges()
	var maker_id: String = str(opts.get("maker_id", owner_id)).strip_edges()
	if maker_id != "":
		art["maker_id"] = maker_id
	var iid: String = db.add("items", art)
	if owner_id != "":
		db.set_owner(art, owner_id)
	var emit_ev: bool = bool(opts.get("emit_event", true))
	var prov_opts := {
		"person_id": maker_id,
		"sect_id": str(opts.get("sect_id", "")),
		"place_id": str(opts.get("place_id", "")),
		"cause_ref": str(opts.get("cause_ref", "")),
		"note": str(opts.get("note", "")),
		"item": art,
	}
	record_provenance(db, iid, "forged", year, season, prov_opts, emit_ev, _gd)
	if owner_id != "" and owner_id != maker_id and db.table_of(owner_id) == "people":
		var claim_opts := prov_opts.duplicate()
		claim_opts["person_id"] = owner_id
		claim_opts["from_person_id"] = maker_id
		record_provenance(db, iid, "claimed", year, season, claim_opts, emit_ev, _gd)
	return iid


## Transfers [param item_id] to [param new_owner_id] in [param db] and records provenance in `WorldLedgers`
## (plus Auto-Pause chronicle emit) when the item is legendary/unique or already tracked.
static func transfer_tracked_artifact(
	db: WorldDB,
	item_id: String,
	new_owner_id: String,
	action: String,
	year: int,
	season: int = 0,
	opts: Dictionary = {}
) -> Dictionary:
	if db == null or item_id == "":
		return {"ok": false, "recorded": false, "event_id": ""}
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty():
		return {"ok": false, "recorded": false, "event_id": ""}
	var prev_owner: String = str(item.get("owner_id", "")).strip_edges()
	db.set_owner(item, new_owner_id)
	var is_place_owner: bool = new_owner_id != "" and db.table_of(new_owner_id) == "places"
	if action == "lost" or is_place_owner:
		db.mark_lost(item, true)
	elif new_owner_id != "":
		db.mark_lost(item, false)
	var prov_opts: Dictionary = opts.duplicate()
	if not prov_opts.has("person_id") and not is_place_owner and db.table_of(new_owner_id) == "people":
		prov_opts["person_id"] = new_owner_id
	if not prov_opts.has("from_person_id") and prev_owner != "" and db.table_of(prev_owner) == "people":
		prov_opts["from_person_id"] = prev_owner
	if not prov_opts.has("place_id") and is_place_owner:
		prov_opts["place_id"] = new_owner_id
	prov_opts["item"] = item
	var res: Dictionary = record_provenance(
		db, item_id, action, year, season, prov_opts, bool(opts.get("emit_event", true))
	)
	res["ok"] = true
	return res


## True iff [param named_id] is a repeatable, craftable named template (present in items_named.json,
## [method is_unique] is false, and "craft" appears in [code]sources[/code]; artifact-refining.md Rule 6).
func is_craftable_named(named_id: String) -> bool:
	var t: Dictionary = _gd.named_item(named_id)
	return not t.is_empty() and not is_unique(named_id) and Array(t.get("sources", [])).has("craft")


## Valuation of an [code]artifact_blueprint[/code] for [param named_id] (artifact-refining.md Rule 6):
## [code]max(1, ceil((base.base_value * tier[blueprint_min_tier[grade]].value_scale * grade.value_mult * blueprint_value_mult) - 1e-6))[/code].
## Degrades to [code]1[/code] when [param named_id] is missing or removed from data.
func blueprint_value_for(named_id: String) -> int:
	var t: Dictionary = _gd.named_item(named_id)
	if t.is_empty():
		return 1
	var base: Dictionary = _gd.artifact_base(str(t.get("base", "")))
	if base.is_empty():
		return 1
	var grade: int = int(t.get("grade", 1))
	var cfg: Dictionary = _gd.file("crafting_refining")
	var min_t: int = _arr_int(cfg.get("blueprint_min_tier", [0, 0, 1, 2]), grade, 0, 0)
	var raw: float = (
		float(base.get("base_value", 1))
		* float(_gd.artifact_tier(min_t).get("value_scale", 1.0))
		* float(_gd.artifact_grade(grade).get("value_mult", 1.0))
		* float(cfg.get("blueprint_value_mult", 1.5))
	)
	return maxi(1, int(ceil(raw - 1e-6)))


## Market value of an [code]artifact_blueprint[/code] item record (degrades to 1 for removed templates).
func blueprint_value(item: Dictionary) -> int:
	return blueprint_value_for(str(item.get("template", "")))


## Constructs a repeatable [code]artifact_blueprint[/code] item record for [param named_id] (artifact-refining.md Rule 6).
## Returns [code]{}[/code] when [param named_id] is unknown, unique, or non-craftable.
func artifact_blueprint(named_id: String, qty: int = 1, opts: Dictionary = {}) -> Dictionary:
	if not is_craftable_named(named_id):
		return {}
	var t: Dictionary = _gd.named_item(named_id)
	var rec := {
		"kind": "artifact_blueprint",
		"name": "%s Blueprint (Đồ Phổ)" % str(t.get("name", named_id)),
		"name_key": "item.artifact_blueprint",
		"name_params": {"named_key": named_id},
		"template": named_id,
		"grade": int(t.get("grade", 1)),
		"qty": maxi(qty, 1),
		"value": blueprint_value_for(named_id),
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
	}
	var om: String = str(opts.get("origin_market", ""))
	if om != "":
		rec["origin_market"] = om
	return rec


## True iff [param item] is a stackable item kind (normal pills, materials, non-Phù-Bảo talismans,
## and repeatable artifact blueprints). Non-merging instances ([code]is_phu_bao: true[/code] and
## [code]talisman_pattern[/code]) always return false.
static func is_stackable(item: Dictionary) -> bool:
	var kind: String = str(item.get("kind", ""))
	return (
		not bool(item.get("is_phu_bao", false))
		and kind != "talisman_pattern"
		and kind in ["pill", "material", "talisman", "artifact_blueprint"]
	)


## Canonical 8-key item stack key (item-database.md Formulas G, synced with market.md add_or_merge):
## [code][kind, template, quality, tier, grade, bound, reserved, origin_market][/code].
## Returns an empty Array [code][][/code] for any non-stackable item kind (`is_phu_bao: true`,
## `talisman_pattern`, `artifact`, `herb`, `cong_phap`, `diagram_manual`, `storage`, `beast_egg`,
## `insect_brood`, `treasure`) so two non-stackable instances never share a mergeable stack key.
static func stack_key(item: Dictionary) -> Array:
	if not is_stackable(item):
		return []
	return [
		str(item.get("kind", "")),
		str(item.get("template", "")),
		int(item.get("quality", 0)),
		int(item.get("tier", 0)),
		int(item.get("grade", 0)),
		bool(item.get("bound", false)),
		bool(item.get("reserved", false)),
		str(item.get("origin_market", ""))
	]


## True iff [param a] and [param b] are stackable records belonging to the same owner with identical
## canonical 8-key [method stack_key]. Non-merging items (such as [code]is_phu_bao: true[/code]
## instances or [code]talisman_pattern[/code] consumables) always return false.
static func can_stack(a: Dictionary, b: Dictionary) -> bool:
	if not is_stackable(a) or not is_stackable(b) or str(a.get("owner_id", "")) != str(b.get("owner_id", "")):
		return false
	var ka: Array = stack_key(a)
	return not ka.is_empty() and ka == stack_key(b)


## Whether a source may make [param named_id] now (rule 20c): a repeatable template always; a unique one only while
## no record of it exists, and not until `unique_return_years` after a record of it was destroyed (a record kept
## with `destroyed_year` set by the system that destroyed it).
func named_available(db: WorldDB, named_id: String, year: int = 0) -> bool:
	var t: Dictionary = _gd.named_item(named_id)
	if t.is_empty():
		return false
	var cfg: Dictionary = _gd.artifacts_file().named
	var uniq: bool = (
		bool(t.get("unique", false)) or (int(t.get("grade", 0)) + int(cfg.rarity_offset) >= int(cfg.unique_rarity_min))
	)
	if not uniq or db == null:
		return true
	var matches: Array = db.named_items(named_id)
	if matches.is_empty():
		return true
	var wait: int = int(cfg.unique_return_years)
	for raw_it in matches:
		var it: Dictionary = raw_it as Dictionary
		if not it.has("destroyed_year") or year - int(it.destroyed_year) < wait:
			return false
	return true


## Grade rank rolled by data weights, clamped to [param grade_max].
func roll_grade(rng: RandomNumberGenerator, grade_max: int) -> int:
	var cached_g: Variant = (_caches().grades_le as Dictionary).get(grade_max)
	var grades: Array = (
		cached_g as Array
		if cached_g is Array
		else Array(_gd.artifacts_file().get("grades", [])).filter(func(g): return int(g.rank) <= grade_max)
	)
	var g_v: Variant = RngUtils.weighted_pick(rng, grades)
	return int((g_v as Dictionary).get("rank", 0)) if g_v is Dictionary else clampi(grade_max, 0, 5)


func _artifact_name(base: Dictionary, elem: String, affixes: Array) -> String:
	var parts: PackedStringArray = []
	if elem != "":
		parts.append(str(_gd.element(elem).get("word", "")))
	for a in affixes:
		if str(a.word) != "":
			parts.append(str(a.word))
			break
	parts.append(str(base.name))
	return " ".join(parts)


# --- Công pháp ------------------------------------------------------------------


## A technique manual of tier rank 0..3 (cong-phap.md rule 17, Formulas E). Tiers above the
## commons are authored, so they come from the catalogue. [param names] fixes the elements
## (empty = roll). [param opts]: kind ("main" or "secret"), root (the LinhCan a player offer
## leans toward).
func cong_phap(
	rng: RandomNumberGenerator, tier_rank: int, names: Array = [], flavor_name: String = "", opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = _gd.cong_phap_file()
	var caches: Dictionary = _caches()
	var kind: String = str(opts.get("kind", "main"))
	var force_generated: bool = bool(opts.get("force_generated", false))
	var has_special_elem: bool = false
	if not force_generated and not names.is_empty():
		var base_cycle: Array = _gd.element_cycle()
		for raw_e in names:
			if not base_cycle.has(str(raw_e)):
				has_special_elem = true
				break
	if has_special_elem or not (caches.commons_set as Dictionary).has(tier_rank):
		var t: Dictionary = _catalogue_pick(rng, tier_rank, kind, names)
		if not t.is_empty():
			return manual_from_template(t)
		if not (caches.commons_set as Dictionary).has(tier_rank):
			tier_rank = int(cfg.commons_tiers[-1])
	var tier: Dictionary = _gd.cong_phap_tier(tier_rank)
	var elems: Array = (
		[]
		if kind == "body"
		else (names.duplicate() if not names.is_empty() else _roll_names(rng, cfg, opts.get("root")))
	)
	var prefix_key: String = "body" if elems.is_empty() else (elems[0] if elems.size() == 1 else "multi")
	if not cfg.element_prefixes.has(prefix_key):
		prefix_key = "multi"
	var name: String = flavor_name.substr(0, 40)
	if name == "":
		var pfx_list: Array = Array(cfg.get("element_prefixes", {}).get(prefix_key, []))
		var sfx_list: Array = Array(cfg.get("suffixes", []))
		var pfx_v: Variant = RngUtils.pick(rng, pfx_list) if not pfx_list.is_empty() else "Tiên"
		var sfx_v: Variant = RngUtils.pick(rng, sfx_list) if not sfx_list.is_empty() else "Quyết"
		name = "%s %s" % [str(pfx_v if pfx_v != null else "Tiên"), str(sfx_v if sfx_v != null else "Quyết")]
	var bonuses: Array = []
	var pool: Array = (caches.gen_bonus_pool as Array).duplicate()
	var q_sum: float = 0.0
	var n: int = int(tier.bonus_count) + (int(cfg.secret_art_bonus_extra) if kind == "secret" else 0)
	for i in n:
		if pool.is_empty():
			break
		var b_v: Variant = RngUtils.pick(rng, pool)
		if not (b_v is Dictionary):
			break
		var b: Dictionary = b_v as Dictionary
		pool.erase(b)
		var b_min: float = float(b.min)
		var b_max: float = float(b.max)
		var span: float = b_max - b_min
		var v: float = (
			snappedf(rng.randf_range(b_min, b_max), 0.1) if not is_equal_approx(b_max, b_min) else snappedf(b_min, 0.1)
		)
		bonuses.append({"stat": b.stat, "value": v})
		q_sum += 0.5 if is_equal_approx(span, 0.0) else clampf((v - b_min) / span, 0.0, 1.0)
	var q: float = q_sum / float(bonuses.size()) if not bonuses.is_empty() else 0.5
	var tech_id: String = "gen_%d" % rng.randi()
	return {
		"kind": "cong_phap",
		"name": name,
		"tech_id": tech_id,
		"tier": int(tier.rank),
		"tier_name": tier.name,
		"tech_kind": kind,
		"names": elems,
		"layers": int(tier.layers),
		"bonuses": bonuses,
		"abilities": common_ability(tech_id, elems, kind),
		"seal_clusters": [],
		"origin": "generated",
		"value": _manual_price(cfg, tier, q),
		"owner_id": "",
	}


## A generated common's one ability (Cultivation Techniques rule 17): an art of the library's common tier from an
## element the technique names (element-less for a body technique), unlocked at layer 1. Drawn from a keyed stream on
## [param tech_id] (ADR-0002 decision 4), so it is the technique's own and takes no draw from the session stream.
## Returns [{ability_id, unlock_layer}], or [] when the pool has no art for its elements.
func common_ability(tech_id: String, elems: Array, kind: String) -> Array:
	var caches: Dictionary = _caches()
	var by_elem: Dictionary = caches.common_by_elem as Dictionary
	var pool: Array
	if kind == "body":
		var bv: Variant = by_elem.get("")
		if not (bv is Array) or (bv as Array).is_empty():
			return []
		pool = bv as Array
	elif elems.size() == 1:
		var ev: Variant = by_elem.get(str((caches.to_engine as Dictionary).get(str(elems[0]), "?")))
		if ev is Array and not (ev as Array).is_empty():
			pool = ev as Array
		else:
			var fb1: Variant = by_elem.get("")
			if not (fb1 is Array) or (fb1 as Array).is_empty():
				return []
			pool = fb1 as Array
	else:
		var to_engine: Dictionary = caches.to_engine as Dictionary
		pool = []
		var seen_eng := {}
		for e in elems:
			var eng_s: String = str(to_engine.get(str(e), "?"))
			if seen_eng.has(eng_s):
				continue
			seen_eng[eng_s] = true
			var bkt: Variant = by_elem.get(eng_s)
			if bkt is Array:
				pool.append_array(bkt as Array)
		if pool.is_empty():
			var fb2: Variant = by_elem.get("")
			if not (fb2 is Array) or (fb2 as Array).is_empty():
				return []
			pool = fb2 as Array
		else:
			pool.sort()
	var r := RandomNumberGenerator.new()
	r.seed = RngUtils.stable_hash("ability:" + tech_id)
	return [{"ability_id": pool[r.randi_range(0, pool.size() - 1)], "unlock_layer": 1}]


## Base spirit-stone value of a formation `diagram_manual` by [param grade] (`0..4`; market.md F3,
## item-database.md Rule 9). Reads `crafting_diagrams.json` `diagram_manual_base_value` if present,
## else `economy.json` `appraisal.diagram_manual_base_value`.
func diagram_manual_base_value(grade: int) -> int:
	var vals: Variant = _gd.file("crafting_diagrams").get("diagram_manual_base_value", null)
	if not (vals is Array) or (vals as Array).is_empty():
		vals = _gd.file("economy").get("appraisal", {}).get("diagram_manual_base_value", [40, 200, 1200, 6000, 30000])
	return _arr_int(vals as Array if vals is Array else [40, 200, 1200, 6000, 30000], grade, 40)


## Market value of a `diagram_manual` record (never degrades to 1 LT for valid grades 0..4).
func diagram_manual_value(item: Dictionary) -> int:
	return diagram_manual_base_value(int(item.get("grade", 0)))


## A formation manual (trận đồ manual, Formations rule 8; market.md F3): reading it teaches
## combat formation [param diagram_id] (GameSession.learn). Stamps `value` from
## `diagram_manual_base_value[grade]`.
func diagram_manual(diagram_id: String) -> Dictionary:
	var rec: Dictionary = Diagrams.record_of(_gd, diagram_id)
	var grade_count: int = Array(_gd.file("crafting_diagrams").get("strength", {}).get("grade_mult", [])).size()
	var g: int = clampi(int(rec.get("grade", 0)), 0, maxi(0, grade_count - 1) if grade_count > 0 else _max_realm())
	return {
		"kind": "diagram_manual",
		"name": "%s manual (%s)" % [str(rec.get("name", diagram_id)), str(rec.get("name_vi", ""))],
		"diagram_id": diagram_id,
		"grade": g,
		"qty": 1,
		"value": diagram_manual_base_value(g),
		"owner_id": ""
	}


## Returns the authored Công Pháp manual items taught by fixed sect [param sect_key] at or below
## [param rank] (reading `sects_teaching.json["cong_phap"]`; `MP-17`).
func sect_cong_phap_manuals(sect_key: String, rank: String = "tong_chu") -> Array:
	var out: Array = []
	if _gd == null or sect_key == "" or _gd.registry == null or not _gd.registry.has_file(Diagrams.TEACH_FILE):
		return out
	var cp_map: Dictionary = Dictionary(_gd.file(Diagrams.TEACH_FILE).get("cong_phap", {}))
	var entries: Array = Array(cp_map.get(sect_key, []))
	if entries.is_empty():
		return out
	var tpl_by_id: Dictionary = {}
	for raw_t in Array(_gd.cong_phap_file().get("templates", [])):
		if raw_t is Dictionary:
			tpl_by_id[str((raw_t as Dictionary).get("id", ""))] = raw_t
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var need_rank: String = str(ed.get("rank", "ngoai_mon"))
		if not Diagrams.rank_reaches(rank, need_rank):
			continue
		var cid: String = str(ed.get("id", ""))
		if cid != "" and tpl_by_id.has(cid):
			out.append(manual_from_template(tpl_by_id[cid] as Dictionary))
	return out


## Builds an authored Công Pháp manual item dictionary from template [param t].
func manual_from_template(t: Dictionary) -> Dictionary:
	var cfg: Dictionary = _gd.cong_phap_file()
	var tier: Dictionary = _gd.cong_phap_tier(int(t.tier))
	return {
		"kind": "cong_phap",
		"name": t.name,
		"tech_id": t.id,
		"tier": int(t.tier),
		"tier_name": tier.name,
		"tech_kind": t.tech_kind,
		"names": t.names.duplicate(),
		"layers": int(t.layers),
		"bonuses": t.bonuses.duplicate(true),
		"abilities":
		(
			t.abilities.duplicate(true)
			if not Array(t.abilities).is_empty()
			else common_ability(str(t.id), Array(t.names), str(t.tech_kind))
		),
		"passives": Array(t.get("passives", [])).duplicate(true),
		"effects": Array(t.get("effects", [])).duplicate(true),
		"seal_clusters": t.seal_clusters.duplicate(),
		"origin": "authored",
		"value": _manual_price(cfg, tier, 0.5),
		"owner_id": "",
	}


func _catalogue_pick(rng: RandomNumberGenerator, tier_rank: int, kind: String, names: Array) -> Dictionary:
	var all_v: Variant = (_caches().cp_by_tk as Dictionary).get("%d|%s" % [tier_rank, kind])
	if not (all_v is Array) or (all_v as Array).is_empty():
		return {}
	var all: Array = all_v as Array
	if names.is_empty():
		return RngUtils.pick(rng, all)
	var fit: Array = []
	for t in all:
		for e in (t as Dictionary).names:
			if names.has(str(e)):
				fit.append(t)
				break
	return RngUtils.pick(rng, fit) if not fit.is_empty() else {}


func _roll_names(rng: RandomNumberGenerator, cfg: Dictionary, root: Variant) -> Array:
	var n: int = int(cfg.multi_element_count[0]) if RngUtils.chance(rng, float(cfg.multi_element_chance)) else 1
	var out: Array = []
	var cycle: Array = _gd.element_cycle()
	for i in n:
		var left: Array = []
		for e in cycle:
			if not out.has(e):
				left.append(e)
		var from: Array = left
		if root != null and RngUtils.chance(rng, float(cfg.root_bias)):
			var own: Array = []
			for e in left:
				if root.elements.has(e):
					own.append(e)
			if not own.is_empty():
				from = own
		out.append(RngUtils.pick(rng, from))
	return out


func _manual_price(cfg: Dictionary, tier: Dictionary, q: float) -> int:
	return int(roundf(float(tier.value) * (float(cfg.price_base) + float(cfg.price_spread) * q)))


# --- Materials --------------------------------------------------------------------


## A stack of a material.
func material(material_id: String, qty: int) -> Dictionary:
	var m: Dictionary = _gd.material(material_id)
	return {
		"kind": "material",
		"template": material_id,
		"name": m.get("name", material_id),
		"element": m.get("element", ""),
		"qty": maxi(qty, 1),
		"owner_id": "",
		"value": int(m.get("base_value", 1))
	}


## A treasure item. A Linh Căn Quả holds no element: the player picks one at use (linh-can.md
## rule 13). Optional [param opts] supports [code]way_id[/code] (for Way-attuned [code]dao_slip[/code]
## instances), [code]owner_id[/code], [code]name[/code], [code]bound[/code], [code]reserved[/code],
## and [code]origin_market[/code].
func treasure(treasure_id: String, opts: Dictionary = {}) -> Dictionary:
	var t: Dictionary = _gd.treasure(treasure_id)
	var base_name: String = str(t.get("name", treasure_id))
	var rec := {
		"kind": "treasure",
		"template": treasure_id,
		"name": base_name,
		"qty": 1,
		"owner_id": str(opts.get("owner_id", "")),
		"value": int(t.get("base_value", 1))
	}
	var way_id: String = str(opts.get("way_id", "")).strip_edges()
	if way_id != "":
		rec["way_id"] = way_id
		var way_name: String = ""
		if _gd != null and _gd.registry != null and _gd.registry.has_file(DaoWay.DATA_FILE):
			var w: Dictionary = DaoWay.way(_gd, way_id)
			if not w.is_empty():
				way_name = str(w.get("name", "")).strip_edges()
		rec["name"] = "%s · %s" % [base_name, way_name if way_name != "" else way_id]
	var custom_name: String = str(opts.get("name", "")).strip_edges()
	if custom_name != "":
		rec["name"] = custom_name
	for k in ["bound", "reserved"]:
		if opts.has(k):
			rec[k] = bool(opts.get(k, false))
	var om: String = str(opts.get("origin_market", ""))
	if om != "":
		rec["origin_market"] = om
	return rec


## Unit base value of a normal talisman of [param talisman_id] at [param tier] (design/gdd/talismans.md F2):
## fixed-tier templates return [code]base_value[/code] directly; scaled templates return
## [code]round_half_up(base_value * talisman_value_scale[tier])[/code].
func talisman_unit_value(talisman_id: String, tier: int = 0) -> int:
	var t: Dictionary = Talismans.def_of(_gd, talisman_id)
	if t.is_empty():
		return 1
	var bv: float = float(t.get("base_value", 1))
	if str(t.get("tier_mode", "scaled")) == "fixed":
		return maxi(1, round_half_up(bv))
	var sc: float = _arr_float(
		_gd.file("crafting_talismans").get("talisman_value_scale", [1, 6, 35, 200, 1200]), tier, 1.0
	)
	return maxi(1, round_half_up(bv * sc))


## Assessed market value of a [code]talisman[/code] record (per unit for normal stacks, or
## charge-proportioned value for [code]is_phu_bao: true[/code] instances).
func talisman_value(item: Dictionary) -> int:
	if bool(item.get("is_phu_bao", false)):
		return phu_bao_value(item)
	var tid: String = str(item.get("template", ""))
	return (
		talisman_unit_value(tid, int(item.get("tier", 0)))
		if not Talismans.def_of(_gd, tid).is_empty()
		else maxi(1, int(item.get("value", 1)))
	)


## A tiered stack of normal talismans (design/gdd/talismans.md Rule 6, Data Schema Contract).
## Fixed-tier templates automatically resolve to their authored [code]fixed_tier[/code] regardless of
## [param tier]; scaled templates default to tier 0 when [param tier] is negative.
func talisman(
	talisman_id: String,
	qty: int = 1,
	tier: int = -1,
	origin_market: String = "",
	bound: bool = false,
	reserved: bool = false
) -> Dictionary:
	var t: Dictionary = Talismans.def_of(_gd, talisman_id)
	var eff_tier: int = Talismans.resolve_tier(t, tier, _max_realm())
	var unit_val: int = (
		talisman_unit_value(talisman_id, eff_tier) if not t.is_empty() else maxi(1, int(t.get("base_value", 1)))
	)
	return {
		"kind": "talisman",
		"template": talisman_id,
		"name": str(t.get("name", talisman_id)),
		"tier": eff_tier,
		"quality": 0,
		"qty": maxi(qty, 1),
		"owner_id": "",
		"bound": bound,
		"reserved": reserved,
		"origin_market": origin_market,
		"value": unit_val
	}


## Market value of a [code]talisman_pattern[/code] item record (design/gdd/talismans.md Rule 6).
func talisman_pattern_value(item: Dictionary) -> int:
	var cfg: Dictionary = _gd.file("crafting_talismans")
	var fb: int = maxi(1, int(item.get("value", 1)))
	if bool(item.get("is_phu_bao_pattern", false)):
		var max_r: int = _max_realm()
		var pb_min_r: int = mini(int(cfg.get("phu_bao", {}).get("min_realm", 2)), max_r)
		var pb_tier: int = clampi(int(item.get("tier_hint", pb_min_r)), pb_min_r, max_r)
		return _arr_int(cfg.get("phu_bao_pattern_values", [2400, 6000, 12000]), pb_tier - pb_min_r, fb)
	var r: int = clampi(int(item.get("rarity", 2)), 2, _rarity_max())
	return _arr_int(cfg.get("pattern_base_values_by_rarity", [150, 600, 2400, 9000]), r - 2, fb)


## Constructs a non-stacking consumable [code]talisman_pattern[/code] item record
## (design/gdd/talismans.md Rule 6, Data Schema Contract). Enforces [code]qty == 1[/code] and
## [code]rarity[/code] in [code]2..rarity_max[/code]; *Phù Bảo* patterns always compute [code]rarity = tier_hint + 2[/code]
## for tiers [code]min_realm..max_realm[/code] and derive value from [code]crafting_talismans.json[/code].
func talisman_pattern(
	template_id: String, tier_hint: int = 1, is_phu_bao_pattern: bool = false, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = _gd.file("crafting_talismans")
	var max_r: int = _max_realm()
	var r_max: int = _rarity_max()
	var eff_tier: int = clampi(tier_hint, 0, max_r)
	var r: int = 2
	var val: int = 150
	var pat_name: String = str(opts.get("name", ""))
	if is_phu_bao_pattern:
		var pb_min_r: int = mini(int(cfg.get("phu_bao", {}).get("min_realm", 2)), max_r)
		eff_tier = clampi(tier_hint, pb_min_r, max_r)
		var pb_idx: int = maxi(0, eff_tier - pb_min_r)
		var pb_rarities: Array = cfg.get("phu_bao_pattern_rarities", [4, 5, 6])
		r = clampi(_arr_int(pb_rarities, pb_idx, clampi(eff_tier + 2, 4, r_max), 2), 2, r_max)
		val = _arr_int(cfg.get("phu_bao_pattern_values", [2400, 6000, 12000]), pb_idx, 2400)
		if pat_name == "":
			pat_name = "Phù Bảo Đồ Phổ (T%d)" % eff_tier
	else:
		var t: Dictionary = Talismans.def_of(_gd, template_id)
		if not t.is_empty() and str(t.get("tier_mode", "")) == "fixed" and t.get("fixed_tier", null) != null:
			eff_tier = clampi(int(t.fixed_tier), 0, max_r)
		r = clampi(int(opts.get("rarity", clampi(eff_tier + 1, 2, maxi(2, r_max - 1)))), 2, r_max)
		val = _arr_int(cfg.get("pattern_base_values_by_rarity", [150, 600, 2400, 9000]), r - 2, 150)
		if pat_name == "":
			pat_name = "%s Đồ Phổ" % (str(t.get("name", template_id)) if not t.is_empty() else template_id)
	return {
		"kind": "talisman_pattern",
		"name": pat_name,
		"template_id": template_id,
		"template": template_id,
		"tier_hint": eff_tier,
		"is_phu_bao_pattern": is_phu_bao_pattern,
		"rarity": r,
		"qty": 1,
		"value": val,
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
		"origin_market": str(opts.get("origin_market", "")),
	}


## Assessed market value of a [code]is_phu_bao: true[/code] Talisman Treasure record
## (design/gdd/talismans.md F5: [code]round_half_up(full_value * charges / max(1, max_charges))[/code]).
func phu_bao_value(item: Dictionary) -> int:
	var cfg: Dictionary = _gd.file("crafting_talismans")
	var pb_cfg: Dictionary = cfg.get("phu_bao", {})
	var max_ch: int = maxi(1, int(item.get("max_charges", int(pb_cfg.get("charges", 3)))))
	var ch: int = clampi(int(item.get("charges", max_ch)), 0, max_ch)
	if ch <= 0:
		return 0
	var full_v: float = float(item.get("v_q0", 0))
	if full_v <= 0.0:
		var max_r: int = _max_realm()
		var pb_min_r: int = mini(int(pb_cfg.get("min_realm", 2)), max_r)
		var tier: int = clampi(int(item.get("tier", pb_min_r)), pb_min_r, max_r)
		var sc: float = _arr_float(cfg.get("talisman_value_scale", [1, 6, 35, 200, 1200]), tier, 35.0)
		full_v = floor(float(pb_cfg.get("base_value", 60)) * sc + 0.5) * float(max_ch)
	return maxi(1, round_half_up(full_v * float(ch) / float(max_ch)))


## Constructs a non-merging [code]is_phu_bao: true[/code] Talisman Treasure (*Phù Bảo*) record
## (design/gdd/talismans.md Rule 5d, F5). Enforces [code]tier[/code] in [code]2..4[/code],
## [code]rarity = tier + 2[/code] ([code]4..6[/code]), [code]charges = max_charges = 3[/code] by default,
## [code]blind_auto_arm = true[/code], and [code]qty = 1[/code].
func phu_bao(
	tier: int,
	sealed_art_id: String,
	sealed_element: String = "",
	sealed_l4_pts: int = -1,
	maker_id: String = "",
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = _gd.file("crafting_talismans")
	var pb_cfg: Dictionary = cfg.get("phu_bao", {})
	var max_r: int = _max_realm()
	var eff_tier: int = clampi(tier, mini(int(pb_cfg.get("min_realm", 2)), max_r), max_r)
	var max_ch: int = maxi(1, int(pb_cfg.get("charges", 3)))
	var ch: int = clampi(int(opts.get("charges", max_ch)), 0, max_ch)
	var l4_pts: int = int(pb_cfg.get("default_loot_l4_pts", 15)) if sealed_l4_pts < 0 else sealed_l4_pts
	var sc: float = _arr_float(cfg.get("talisman_value_scale", [1, 6, 35, 200, 1200]), eff_tier, 35.0)
	var full_v: int = maxi(1, round_half_up(float(pb_cfg.get("base_value", 60)) * sc)) * max_ch
	var assessed_v: int = 0 if ch <= 0 else maxi(1, round_half_up(float(full_v) * float(ch) / float(max_ch)))
	return {
		"kind": "talisman",
		"is_phu_bao": true,
		"template": str(opts.get("template", "phu_bao")),
		"name": str(opts.get("name", "Phù Bảo: %s" % sealed_art_id)),
		"tier": eff_tier,
		"rarity": eff_tier + 2,
		"quality": 0,
		"qty": 1,
		"charges": ch,
		"max_charges": max_ch,
		"sealed_art_id": sealed_art_id,
		"sealed_element": sealed_element,
		"sealed_l4_pts": l4_pts,
		"maker_id": maker_id,
		"blind_auto_arm": bool(opts.get("blind_auto_arm", true)),
		"default_guard": str(opts.get("default_guard", "own_health_pct <= 50")),
		"v_q0": full_v,
		"value": assessed_v,
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
		"origin_market": str(opts.get("origin_market", "")),
	}


## Random material up to a rarity, optionally matching an element.
func random_material(rng: RandomNumberGenerator, rarity_max: int, element: String = "") -> Dictionary:
	var all_m: Array = _gd.materials()
	var pool: Array = all_m.filter(
		func(m): return int(m.rarity) <= rarity_max and (element == "" or m.element == element)
	)
	if pool.is_empty():
		pool = all_m.filter(func(m): return int(m.rarity) <= maxi(rarity_max, 1))
	if pool.is_empty():
		pool = all_m
	var m_v: Variant = RngUtils.pick(rng, pool)
	if not (m_v is Dictionary) or (m_v as Dictionary).is_empty():
		return {}
	return material(str((m_v as Dictionary).id), 1)


# --- Storage, Eggs, Broods --------------------------------------------------------


## Constructs a non-stacking, slotless carry-capacity `storage` item (`rarity` 1..6;
## trade-goods.md Rule 16a, item-database.md Rule 3, market.md Rules 3-4 & 10).
func storage(rarity: int, opts: Dictionary = {}) -> Dictionary:
	var r: int = clampi(rarity, 1, 6)
	var app_cfg: Dictionary = _gd.file("economy").get("appraisal", {})
	var cap: int = _arr_int(
		app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000]), r - 1, 150, 0
	)
	var val: int = _arr_int(
		app_cfg.get("storage_base_value_by_rarity", [80, 300, 1200, 6000, 25000, 100000]), r - 1, 80
	)
	var names: Array = app_cfg.get(
		"storage_names_by_rarity",
		["Trữ Vật Đại", "Trữ Vật Nang", "Trữ Vật Giới", "Linh Không Giới", "Hư Không Giới", "Tiên Không Giới"]
	)
	var def_name: String = (
		str(names[clampi(r - 1, 0, names.size() - 1)]) if not names.is_empty() else ("Storage R%d" % r)
	)
	return {
		"kind": "storage",
		"template": str(opts.get("template", "storage_r%d" % r)),
		"name": str(opts.get("name", def_name)),
		"rarity": r,
		"capacity": int(opts.get("capacity", cap)),
		"qty": 1,
		"value": int(opts.get("value", val)),
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
		"origin_market": str(opts.get("origin_market", "")),
	}


## Market value of a `storage` item record (`rarity` 1..6).
func storage_value(item: Dictionary) -> int:
	if int(item.get("value", 0)) > 0:
		return int(item.value)
	var vals: Array = _gd.file("economy").get("appraisal", {}).get(
		"storage_base_value_by_rarity", [80, 300, 1200, 6000, 25000, 100000]
	)
	return _arr_int(vals, clampi(int(item.get("rarity", 1)), 1, maxi(1, vals.size())) - 1, 80)


## Constructs a non-stacking `beast_egg` item record (spirit-beasts.md Rule 6, AC-SB-16).
## Enforces `qty == 1`, `rarity` in `1..5`, `realm_index` mapped from `creatures_linh_thu.json`
## `egg_realm_by_rarity` (`[0, 0, 1, 2, 3]`), `"value"` from `egg_value_by_rarity`
## (`[120, 450, 2200, 12000, 45000]`), canonical Hán-Việt `"element"`, and deduplicated
## `"tags": ["companion", "beast", ...family_tags]`.
func beast_egg(family_id: String, rarity: int = 1, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = _gd.file("creatures_linh_thu")
	var fdef: Dictionary = cfg.get("beast_families", {}).get(family_id, {})
	var vals: Array = Array(cfg.get("egg_value_by_rarity", [120, 450, 2200, 12000, 45000]))
	var r: int = clampi(rarity, 1, maxi(1, vals.size()))
	var realm_idx: int = clampi(
		int(opts.get("realm_index", _arr_int(Array(cfg.get("egg_realm_by_rarity", [0, 0, 1, 2, 3])), r - 1, 0, 0))),
		0,
		_max_realm()
	)
	var val: int = maxi(1, int(opts.get("value", _arr_int(vals, r - 1, 120))))
	var species: String = str(opts.get("species", fdef.get("name_vi", fdef.get("name", family_id))))
	var tags: Array = ["companion", "beast"]
	for tg in Array(opts.get("tags", fdef.get("tags", []))):
		var ts: String = str(tg)
		if ts != "" and not tags.has(ts):
			tags.append(ts)
	var rec := {
		"kind": "beast_egg",
		"template": str(opts.get("template", "egg_%s_r%d" % [family_id, r])),
		"name": str(opts.get("name", "Trứng %s" % species)),
		"family_id": family_id,
		"species": species,
		"element": str(opts.get("element", fdef.get("default_element", "phong"))),
		"realm_index": realm_idx,
		"rarity": r,
		"qty": 1,
		"value": val,
		"tags": tags,
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
	}
	var om: String = str(opts.get("origin_market", ""))
	if om != "":
		rec["origin_market"] = om
	return rec


## Market value of a `beast_egg` record (spirit-beasts.md Rule 6, creatures_linh_thu.json `egg_value_by_rarity`).
func beast_egg_value(item: Dictionary) -> int:
	if int(item.get("value", 0)) > 0:
		return int(item.value)
	var vals: Array = _gd.file("creatures_linh_thu").get("egg_value_by_rarity", [120, 450, 2200, 12000, 45000])
	return _arr_int(vals, clampi(int(item.get("rarity", 1)), 1, maxi(1, vals.size())) - 1, 120)


## Constructs a non-stacking `insect_brood` item record (spirit-beasts.md Rule 8, AC-SB-16).
## Enforces `qty == 1`, `tier` in `0..4`, `start_count` from `creatures_linh_trung.json`
## `hatch_start_count` (`20`), `"value"` from `brood_value_by_tier` (`[120, 500, 2600, 15000, 60000]`),
## canonical Hán-Việt `"element"`, and deduplicated `"tags": ["companion", "insect", "swarm", species_id]`.
func insect_brood(species_id: String, tier: int = 0, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = _gd.file("creatures_linh_trung")
	var sdef: Dictionary = cfg.get("species", {}).get(species_id, {})
	var t: int = clampi(tier, 0, _max_realm())
	var start_count: int = maxi(1, int(opts.get("start_count", maxi(1, int(cfg.get("hatch_start_count", 20))))))
	var val: int = maxi(
		1,
		int(opts.get("value", _arr_int(Array(cfg.get("brood_value_by_tier", [120, 500, 2600, 15000, 60000])), t, 120)))
	)
	var sp_name: String = str(sdef.get("name_vi", sdef.get("name", species_id)))
	var tags: Array = ["companion", "insect", "swarm"]
	if species_id != "" and not tags.has(species_id):
		tags.append(species_id)
	if opts.has("tags"):
		for tg in Array(opts.get("tags", [])):
			var ts: String = str(tg)
			if ts != "" and not tags.has(ts):
				tags.append(ts)
	var rec := {
		"kind": "insect_brood",
		"template": str(opts.get("template", "brood_%s_t%d" % [species_id, t])),
		"name": str(opts.get("name", "Trùng Noãn %s (T%d)" % [sp_name, t])),
		"species_id": species_id,
		"element": str(opts.get("element", sdef.get("element", ""))),
		"tier": t,
		"start_count": start_count,
		"qty": 1,
		"value": val,
		"tags": tags,
		"bound": bool(opts.get("bound", false)),
		"reserved": bool(opts.get("reserved", false)),
		"owner_id": str(opts.get("owner_id", "")),
	}
	var om: String = str(opts.get("origin_market", ""))
	if om != "":
		rec["origin_market"] = om
	return rec


## Market value of an `insect_brood` record (spirit-beasts.md Rule 8, creatures_linh_trung.json `brood_value_by_tier`).
func insect_brood_value(item: Dictionary) -> int:
	if int(item.get("value", 0)) > 0:
		return int(item.value)
	var vals: Array = _gd.file("creatures_linh_trung").get("brood_value_by_tier", [120, 500, 2600, 15000, 60000])
	return _arr_int(vals, int(item.get("tier", 0)), 120)


# --- Shared -------------------------------------------------------------------------


## Market value of any item record (per unit for stacks).
func value_of(item: Dictionary) -> int:
	match str(item.get("kind", "")):
		"herb":
			return herb_value(item)
		"pill":
			return pill_value(item)
		"artifact":
			if int(item.get("value", 0)) > 0:
				return int(item.value)
			var base: Dictionary = _gd.artifact_base(str(item.get("base", "")))
			if not base.is_empty():
				return maxi(
					1,
					round_half_up(
						(
							float(base.get("base_value", 1))
							* float(_gd.artifact_grade(int(item.get("grade", 0))).get("value_mult", 1.0))
							* float(_gd.artifact_tier(int(item.get("tier", 0))).get("value_scale", 1.0))
						)
					)
				)
			return maxi(1, int(item.get("value", 1)))
		"artifact_blueprint":
			return blueprint_value(item)
		"diagram_manual":
			return diagram_manual_value(item)
		"talisman":
			return talisman_value(item)
		"talisman_pattern":
			return talisman_pattern_value(item)
		"storage":
			return storage_value(item)
		"beast_egg":
			return beast_egg_value(item)
		"insect_brood":
			return insect_brood_value(item)
		"treasure":
			return (
				int(item.value)
				if int(item.get("value", 0)) > 0
				else maxi(1, int(_gd.treasure(str(item.get("template", ""))).get("base_value", 1)))
			)
		_:
			return maxi(1, int(item.get("value", 1)))


## One-line description of any item.
func describe(item: Dictionary) -> String:
	match str(item.get("kind", "")):
		"herb":
			return (
				"%s [%s] %.1f năm, E %.2f"
				% [item.name, _gd.element_name(item.element), float(item.age), herb_equivalents(item)]
			)
		"pill":
			return "%s x%d (phẩm %d)" % [item.name, int(item.qty), int(item.quality)]
		"artifact":
			var mods: PackedStringArray = []
			for a in item.get("affixes", []):
				mods.append(ItemCard.format_scoped_mod(_gd, str(a.stat), float(a.value), Array(a.get("scope", []))))
			var named_id: String = str(item.get("named", ""))
			var named_tpl: Dictionary = _gd.named_item(named_id) if named_id != "" else {}
			var raw_mods: Array = Array(item.get("modifiers", []))
			if raw_mods.is_empty() and not named_tpl.is_empty():
				raw_mods = Array(named_tpl.get("modifiers", []))
			for m in raw_mods:
				if m is Dictionary:
					var md: Dictionary = m as Dictionary
					mods.append(
						ItemCard.format_scoped_mod(
							_gd,
							str(md.get("key", md.get("stat", ""))),
							float(md.get("value", 0.0)),
							Array(md.get("scope", []))
						)
					)
			var eff_names: PackedStringArray = []
			var raw_effs: Array = Array(item.get("effects", []))
			if raw_effs.is_empty() and not named_tpl.is_empty():
				raw_effs = Array(named_tpl.get("effects", []))
			for ef in raw_effs:
				var ename: String = str((ef as Dictionary).get("name", "")) if ef is Dictionary else str(ef)
				if ename != "":
					eff_names.append(ename)
			var grant_parts: PackedStringArray = []
			var lib: Dictionary = _gd.file("combat_library")
			var lib_item: Dictionary = lib.get("items", {}).get(named_id, {}) if named_id != "" else {}
			for aname in _resolve_named_grant_names(
				item.get("arts", []), named_tpl.get("arts", []), lib.get("arts", {}), []
			):
				grant_parts.append("Art: %s" % aname)
			for wname in _resolve_named_grant_names(
				item.get("wards", []), named_tpl.get("wards", []), {}, lib_item.get("wards", [])
			):
				grant_parts.append("Ward: %s" % wname)
			for rname in _resolve_named_grant_names(
				item.get("reserve_arts", []), named_tpl.get("reserve_arts", []), {}, lib_item.get("reserve_arts", [])
			):
				grant_parts.append("Reserve: %s" % rname)
			var sections: PackedStringArray = []
			if not mods.is_empty():
				sections.append(", ".join(mods))
			if not eff_names.is_empty():
				sections.append("Effect: " + ", ".join(eff_names))
			if not grant_parts.is_empty():
				sections.append(", ".join(grant_parts))
			return (
				"%s [%s %s%s] ATK %.0f DEF %.0f%s"
				% [
					item.name,
					_gd.artifact_grade(int(item.grade)).name,
					_gd.artifact_tier(int(item.tier)).name,
					(", " + _gd.element_name(item.element)) if item.element != "" else "",
					float(item.attack),
					float(item.defense),
					(" | " + " | ".join(sections)) if not sections.is_empty() else ""
				]
			)
		"cong_phap":
			var els: PackedStringArray = []
			for e in item.get("names", []):
				els.append(_gd.element_name(e))
			var bon: PackedStringArray = []
			for b in item.bonuses:
				bon.append(_gd.format_mod(str(b.stat), float(b.value)))
			var tier: Dictionary = _gd.cong_phap_tier(int(item.tier))
			return (
				"%s [%s %s, %s] %d layers, up to %s%s"
				% [
					item.name,
					item.tier_name,
					item.tech_kind,
					(
						"/".join(els)
						if not els.is_empty()
						else ("body" if str(item.tech_kind) == "body" else "element-free")
					),
					int(item.layers),
					_gd.realm(_gd.realm_index(str(tier.max_realm))).name,
					(" | " + ", ".join(bon)) if not bon.is_empty() else ""
				]
			)
		"material":
			return "%s x%d" % [item.name, int(item.qty)]
		"treasure":
			var tr_tpl: String = str(item.get("template", ""))
			var tr_desc: String = str(_gd.treasure(tr_tpl).get("desc", ""))
			var tr_name: String = str(item.get("name", tr_tpl))
			var wid: String = str(item.get("way_id", "")).strip_edges()
			if wid != "":
				var w_rec: Dictionary = (
					DaoWay.way(_gd, wid)
					if (_gd != null and _gd.registry != null and _gd.registry.has_file(DaoWay.DATA_FILE))
					else {}
				)
				var w_name: String = str(w_rec.get("name", wid))
				var w_title: String = str(w_rec.get("title", ""))
				var head: String = (
					("%s (%s)" % [tr_name, w_title] if w_title != "" else tr_name)
					if tr_name.contains(w_name)
					else "%s (%s)" % [tr_name, "%s · %s" % [w_name, w_title] if w_title != "" else w_name]
				)
				return "%s — %s" % [head, tr_desc] if tr_desc != "" else head
			return "%s — %s" % [tr_name, tr_desc]
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				return (
					"%s [Phù Bảo T%d, %d/%d] %s"
					% [
						str(item.get("name", "Phù Bảo")),
						int(item.get("tier", 2)),
						int(item.get("charges", 3)),
						int(item.get("max_charges", 3)),
						str(item.get("sealed_art_id", ""))
					]
				)
			return (
				"%s x%d — %s"
				% [item.name, int(item.qty), str(Talismans.def_of(_gd, str(item.template)).get("desc", ""))]
			)
		"talisman_pattern":
			return (
				"%s (%s, T%d)"
				% [
					str(item.get("name", item.get("template_id", "?"))),
					"Phù Bảo" if bool(item.get("is_phu_bao_pattern", false)) else "Phù Lục Đồ",
					int(item.get("tier_hint", 1))
				]
			)
		"artifact_blueprint":
			return (
				"%s x%d (%s)"
				% [
					str(item.get("name", item.get("template", "?"))),
					int(item.get("qty", 1)),
					_gd.artifact_grade(int(item.get("grade", 1))).name
				]
			)
		"beast_egg":
			var el_e: String = str(item.get("element", ""))
			return (
				"%s [R%d%s] %d LT"
				% [
					str(item.get("name", item.get("species", "Beast Egg"))),
					int(item.get("rarity", 1)),
					(", " + _gd.element_name(el_e)) if el_e != "" else "",
					beast_egg_value(item)
				]
			)
		"insect_brood":
			var el_b: String = str(item.get("element", ""))
			return (
				"%s [T%d, x%d%s] %d LT"
				% [
					str(item.get("name", item.get("species_id", "Insect Brood"))),
					int(item.get("tier", 0)),
					int(item.get("start_count", 20)),
					(", " + _gd.element_name(el_b)) if el_b != "" else "",
					insect_brood_value(item)
				]
			)
	return str(item.get("name", "?"))


func _resolve_named_grant_names(
	rec_list: Variant, tpl_list: Variant, lib_map: Dictionary, lib_arr: Variant
) -> PackedStringArray:
	var out: PackedStringArray = []
	var src: Array = (
		Array(tpl_list)
		if tpl_list is Array and not (tpl_list as Array).is_empty()
		else (Array(rec_list) if rec_list is Array else [])
	)
	var lib_entries: Array = Array(lib_arr) if lib_arr is Array else []
	for entry in src:
		var gid: String = str((entry as Dictionary).get("id", "")) if entry is Dictionary else str(entry)
		var gname: String = str((entry as Dictionary).get("name", "")) if entry is Dictionary else ""
		if gname == "" and gid != "":
			if lib_map.has(gid) and lib_map[gid] is Dictionary:
				gname = str((lib_map[gid] as Dictionary).get("name", ""))
			if gname == "":
				for le in lib_entries:
					if le is Dictionary and str((le as Dictionary).get("id", "")) == gid:
						gname = str((le as Dictionary).get("name", ""))
						break
		var final_n: String = gname if gname != "" else gid
		if final_n != "":
			out.append(final_n)
	return out
