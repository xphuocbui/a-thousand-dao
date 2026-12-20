class_name MapProduction
extends RefCounted

## Resource sites, production and reserves (design/gdd/travel-map.md rules 19-22 and 25, Formulas H, I and L).

const DATA_FILE := "map_resources"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

static var _mp_pi_herb := PackedFloat64Array()
static var _mp_pi_ore := PackedFloat64Array()
static var _mp_pi_beast := PackedFloat64Array()
static var _mp_pi_spec := PackedFloat64Array()
static var _mp_loc_pop := PackedFloat64Array()
static var _mp_hs_reserve := PackedFloat64Array()
static var _mp_hs_holder := PackedByteArray()
static var _mp_hs_scar := PackedFloat64Array()
static var _mp_hs_wprod := PackedFloat64Array()
static var _mp_hs_spoils := PackedInt32Array()
static var _mp_site_reserve := PackedFloat64Array()
static var _mp_site_holder := PackedByteArray()
static var _mp_site_scar := PackedFloat64Array()
static var _mp_site_wprod := PackedFloat64Array()
static var _mp_site_spoils := PackedInt32Array()

static var _herb_rw_cache: Dictionary = {}
static var _beast_ws_cache: Dictionary = {}
static var _site_split_cache: Dictionary = {}
static var _prod_places_cache: Dictionary = {}
static var _lazy_herb_state: Dictionary = {}
static var _season_split_gd_id: int = 0
static var _season_split_per_prov: bool = false
static var _season_split_ngoods: int = -1
static var _season_split_bundle: Array = []
static var _reg_v_flat_cache := PackedFloat64Array()
static var _reg_v_nz_cache: Array = []
static var _sw_db_id: int = 0
static var _sw_gd_id: int = 0
static var _sw_n_places: int = -1
static var _sw_reach: int = -1
static var _sw_cell: int = 1
static var _sw_xs := PackedInt32Array()
static var _sw_ys := PackedInt32Array()
static var _sw_ws := PackedFloat64Array()
static var _sw_buckets: Dictionary = {}


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_prod_places_cache.erase(db_id)
	_lazy_herb_state.erase(db_id)
	if _sw_db_id == db_id:
		_sw_db_id = 0
		_sw_gd_id = 0
		_sw_n_places = -1
		_sw_reach = -1
		_sw_xs.clear()
		_sw_ys.clear()
		_sw_ws.clear()
		_sw_buckets.clear()


## Materializes deferred `local.last_herbs` and `herb_site.by_good` dicts when `lazy_pv` skipped them during ticks.
static func flush_lazy_herbs(db: WorldDB) -> void:
	if db == null:
		return
	var st_v: Variant = _lazy_herb_state.get(db.get_instance_id())
	if not (st_v is Dictionary):
		return
	var st_h: Dictionary = st_v as Dictionary
	if not bool(st_h.get("dirty", false)):
		return
	var gd: GameData = st_h.get("gd") as GameData
	var geo_bundle: Dictionary = st_h.get("geo_bundle", {}) as Dictionary
	var loc_dicts: Array = st_h.get("loc_dicts", []) as Array
	var hs_dicts: Array = st_h.get("hs_dicts", []) as Array
	var hs_places: Array = st_h.get("hs_places", []) as Array
	var rare_kinds: Array = st_h.get("rare_kinds", []) as Array
	var loc_herb_out: PackedFloat64Array = st_h.get("loc_herb_out", PackedFloat64Array()) as PackedFloat64Array
	var hs_out: PackedFloat64Array = st_h.get("hs_out", PackedFloat64Array()) as PackedFloat64Array
	if gd == null:
		st_h["dirty"] = false
		return
	var n_loc: int = mini(loc_dicts.size(), loc_herb_out.size())
	var prev_lh: PackedFloat64Array = (
		st_h["prev_lh_bg"] as PackedFloat64Array
		if st_h.has("prev_lh_bg")
		else PackedFloat64Array()
	)
	if prev_lh.size() != n_loc:
		prev_lh = PackedFloat64Array()
		prev_lh.resize(n_loc)
		prev_lh.fill(-1.0)
	for i in n_loc:
		var cur_v: float = loc_herb_out[i]
		if prev_lh[i] < 0.0 or int(prev_lh[i]) != int(cur_v):
			var loc_c: Dictionary = loc_dicts[i] as Dictionary
			loc_c["last_herbs"] = herb_split(gd, loc_c.get("herbs", []), int(cur_v), false)
		prev_lh[i] = cur_v
	st_h["prev_lh_bg"] = prev_lh
	var n_hs: int = mini(mini(hs_dicts.size(), hs_places.size()), hs_out.size())
	var prev_hs_bg: PackedFloat64Array = (
		st_h["prev_hs_bg"] as PackedFloat64Array
		if st_h.has("prev_hs_bg")
		else PackedFloat64Array()
	)
	if prev_hs_bg.size() != n_hs:
		prev_hs_bg = PackedFloat64Array()
		prev_hs_bg.resize(n_hs)
		prev_hs_bg.fill(-1.0)
	for i in n_hs:
		var cur_h: float = hs_out[i]
		if prev_hs_bg[i] < 0.0 or int(prev_hs_bg[i]) != int(cur_h):
			var p_c: Dictionary = hs_places[i] as Dictionary
			var hsite_c: Dictionary = hs_dicts[i] as Dictionary
			hsite_c["by_good"] = herb_split(
				gd, p_c.get("herb_grounds", []), int(cur_h), str(p_c.get("kind", "")) in rare_kinds
			)
		prev_hs_bg[i] = cur_h
	st_h["prev_hs_bg"] = prev_hs_bg
	st_h["dirty"] = false


## Invalidates cached production place rows (including baked [code]land_d[/code]) for [param db],
## or for all worlds when [param db] is [code]null[/code].
static func invalidate_prod_places_cache(db: WorldDB = null) -> void:
	if db == null:
		_prod_places_cache.clear()
		return
	_prod_places_cache.erase(db.get_instance_id())


static func _split_packed(keys: PackedStringArray, weights: PackedInt64Array, total: int, value: int) -> Dictionary:
	var out := {}
	if total <= 0 or value <= 0:
		return out
	var n: int = keys.size()
	if n == 1:
		out[keys[0]] = value
		return out
	var rem_v := PackedInt64Array()
	var rem_k := PackedStringArray()
	rem_v.resize(n)
	rem_k.resize(n)
	var given: int = 0
	for i in n:
		var k: String = keys[i]
		var prod: int = value * weights[i]
		var part: int = prod / total
		out[k] = part
		given += part
		rem_v[i] = prod % total
		rem_k[i] = k
	var left: int = value - given
	if left <= 0:
		return out
	for i in left:
		var best: int = i
		var best_v: int = rem_v[i]
		var best_k: String = rem_k[i]
		for j in range(i + 1, n):
			var rv: int = rem_v[j]
			if rv > best_v or (rv == best_v and rem_k[j] < best_k):
				best = j
				best_v = rv
				best_k = rem_k[j]
		if best != i:
			rem_v[best] = rem_v[i]
			rem_k[best] = rem_k[i]
			rem_v[i] = best_v
			rem_k[i] = best_k
		out[best_k] = int(out[best_k]) + 1
	return out


static func _split_largest_remainder(ws: Array, total: int, value: int) -> Dictionary:
	if total <= 0 or value <= 0:
		return {}
	var n: int = ws.size()
	var keys := PackedStringArray()
	var weights := PackedInt64Array()
	keys.resize(n)
	weights.resize(n)
	for i in n:
		keys[i] = str((ws[i] as Array)[0])
		weights[i] = int((ws[i] as Array)[1])
	return _split_packed(keys, weights, total, value)


static func _herb_rw_map(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var cached: Variant = _herb_rw_cache.get(gid)
	if cached != null:
		return cached as Dictionary
	var cfg: Dictionary = _cfg(gd)
	var omega: float = float(cfg.get("rarity_weight", 0.5))
	var rare_min: int = int(cfg.get("rare_ground", {}).get("rarity_min", 99))
	var m: Dictionary = {}
	for h in gd.file("items_herbs").get("herbs", []):
		var rar: int = int(h.get("rarity", 1))
		var p_n: float = pow(omega, rar - 1)
		m[str(h.id)] = [p_n, 1.0 if rar >= rare_min else p_n]
	_herb_rw_cache[gid] = m
	return m


static func _beast_ws_entry(gd: GameData) -> Array:
	var gid: int = gd.get_instance_id()
	var cached: Variant = _beast_ws_cache.get(gid)
	if cached != null:
		return cached as Array
	var cfg: Dictionary = _cfg(gd)
	var rk: Dictionary = cfg.get("resource_kind", {})
	var grounds: Array = []
	for g in rk:
		if str(rk[g]) == "beast" and not gd.material(str(g)).is_empty():
			grounds.append(str(g))
	grounds.sort()
	var omega: float = float(cfg.get("rarity_weight", 0.5))
	var ws: Array = []
	var total: int = 0
	for g in grounds:
		var w: int = int(round(pow(omega, int(gd.material(g).get("rarity", 1)) - 1) * 1000000.0))
		ws.append([g, w])
		total += w
	var entry: Array = [ws, total]
	_beast_ws_cache[gid] = entry
	return entry


static func _site_split_map(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var cached: Variant = _site_split_cache.get(gid)
	if cached != null:
		return cached as Dictionary
	var cfg: Dictionary = _cfg(gd)
	var raw: Variant = cfg.get("site_split", {})
	var out: Dictionary = {}
	if raw is Dictionary:
		var omega: float = float(cfg.get("rarity_weight", 0.5))
		for res_key in raw as Dictionary:
			var arr_v: Variant = (raw as Dictionary)[res_key]
			if not (arr_v is Array):
				continue
			var goods: Array = []
			for g in arr_v as Array:
				var gs: String = str(g)
				if not gd.material(gs).is_empty() and not goods.has(gs):
					goods.append(gs)
			if goods.size() < 2:
				continue
			goods.sort()
			var ws: Array = []
			var keys := PackedStringArray()
			var weights := PackedInt64Array()
			var total: int = 0
			for g in goods:
				var gs: String = str(g)
				var w: int = int(round(pow(omega, int(gd.material(gs).get("rarity", 1)) - 1) * 1000000.0))
				ws.append([gs, w])
				keys.append(gs)
				weights.append(w)
				total += w
			if total > 0:
				out[str(res_key)] = [ws, total, keys, weights]
	_site_split_cache[gid] = out
	return out


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(DATA_FILE)


static func _site_grade(cfg: Dictionary, place: Dictionary) -> String:
	var land: float = LandQi.effective_base_density(place, true)
	var grade: String = "small"
	for g in cfg.grade_by_density:
		if land >= float(g[0]):
			grade = str(g[1])
			break
	if cfg.site_grade_value.has(str(place.get("site_grade", ""))):
		grade = str(place.site_grade)
	return grade


## Rule 20: the resource a site yields: {resource, kind}. An authored resource (a mine's name, a lair's or special
## site's good) takes its kind from map_resources.json's resource_kind (ore when unlisted); otherwise the land decides
## between linh thạch and its top element's ore.
static func site_resource(gd: GameData, place: Dictionary) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	if str(place.get("resource", "")) != "":
		var r: String = str(place.resource)
		return {"resource": r, "kind": str(cfg.get("resource_kind", {}).get(r, "ore"))}
	var shares: Dictionary = place.get("qi", {}).get("shares", {})
	var land: float = LandQi.effective_base_density(place, true)
	var em: float = float(shares.get("tho", 0.0)) + float(shares.get("kim", 0.0))
	if (
		str(place.get("site_kind", place.get("kind", ""))) == "spirit_vein"
		or (land >= float(cfg.linh_thach_density_min) and em >= float(cfg.linh_thach_shares_min))
	):
		return {"resource": "linh_thach", "kind": "linh_thach"}
	var top: String = "tho"
	for e in shares:
		if float(shares[e]) > float(shares.get(top, 0.0)):
			top = str(e)
	return {"resource": str(cfg.ore_by_element.get(top, "tinh_thiet")), "kind": "ore"}


## The site record WorldBuilder stores on a place: resource, grade, base output (Formula H) and reserve (Formula I),
## the start reserve picked by [param pick] (an index into reserve_start_choices).
static func init_site(gd: GameData, place: Dictionary, pick: int) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var res: Dictionary = site_resource(gd, place)
	var grade: String = _site_grade(cfg, place)
	var base: float = (
		float(cfg.site_grade_value[grade])
		* float(cfg.kind_value_mult[res.kind])
		/ maxf(1.0, float(cfg.unit_value.get(res.resource, 1)))
	)
	var rmax: float = float(cfg.reserve_seasons) * base
	var choices: Array = cfg.reserve_start_choices
	return {
		"resource": res.resource,
		"kind": res.kind,
		"grade": grade,
		"base_output": snappedf(base, 0.01),
		"reserve_max": snappedf(rmax, 0.01),
		"reserve": snappedf(rmax * float(choices[clampi(pick, 0, choices.size() - 1)]), 0.01),
		"worked": true,
		"last_output": 0.0
	}


## A herb site on a place that holds herb grounds (Travel & Map rule 20's herb ground kind; Trade Goods rule 5): its
## Formula H value of herbs a season by its grade (land density), shared among the grounds' herbs by Trade Goods
## Formula A ([method herb_split]); reserve and recovery as any site.
static func init_herb_site(gd: GameData, place: Dictionary, pick: int) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var grade: String = _site_grade(cfg, place)
	var base: float = float(cfg.site_grade_value[grade]) * float(cfg.kind_value_mult.herb)
	var rmax: float = float(cfg.reserve_seasons) * base
	var choices: Array = cfg.reserve_start_choices
	return {
		"resource": "herb",
		"kind": "herb",
		"grade": grade,
		"base_output": snappedf(base, 0.01),
		"reserve_max": snappedf(rmax, 0.01),
		"reserve": snappedf(rmax * float(choices[clampi(pick, 0, choices.size() - 1)]), 0.01),
		"worked": true,
		"last_output": 0.0
	}


## Formula H2's record for a settlement: its population P = w_size · livability, the herbs that fit it ([param herbs],
## {herb, fit}) and the ore of its strongest base element with that element's share.
static func init_local(gd: GameData, place: Dictionary, herbs: Array) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var so: Dictionary = cfg.get("settlement_output", {})
	var liv: float = float(place.get("livability", 0.0))
	if liv <= 0.0:
		liv = float(so.get("livability_default", 1.0))
	var pop: float = float(so.get("w_size", {}).get(str(place.get("kind", "")), 0.0)) * liv
	var shares: Dictionary = place.get("qi", {}).get("shares", {})
	var top: String = ""
	for e in ["moc", "hoa", "tho", "kim", "thuy"]:
		if top == "" or float(shares.get(e, 0.0)) > float(shares.get(top, 0.0)):
			top = e
	return {
		"pop": snappedf(pop, 0.001),
		"herbs": herbs,
		"ore": str(cfg.ore_by_element.get(top, "tinh_thiet")),
		"s_top": float(shares.get(top, 0.0)),
		"last_herbs": {},
		"last_ore": 0.0
	}


## Formula H2: a settlement's herb value and ore value this season, before the split among herbs, times D_f.
static func local_output(gd: GameData, db: WorldDB, place: Dictionary) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var so: Dictionary = cfg.get("settlement_output", {})
	var loc: Dictionary = place.get("local", {})
	var rw_map: Dictionary = _herb_rw_map(gd)
	var land: float = LandQi.effective_base_density(place, true)
	var wsum: float = 0.0
	for g in loc.get("herbs", []):
		var rw_e: Variant = rw_map.get(str(g.herb))
		wsum += float(g.fit) * (float((rw_e as Array)[0]) if rw_e != null else 1.0)
	var base: float = float(loc.get("pop", 0.0)) * land
	var el: float = float(cfg.demand_elasticity)
	var dmin: float = float(cfg.demand_min)
	var dmax: float = float(cfg.demand_max)
	var pi: Dictionary = db.get_record("regions", str(place.get("region_id", ""))).get("price_index", {})
	var d_herb: float = clampf(1.0 + el * (float(pi.get("herb", 1.0)) - 1.0), dmin, dmax)
	var d_ore: float = clampf(1.0 + el * (float(pi.get("ore", 1.0)) - 1.0), dmin, dmax)
	return {
		"herb": floor(float(so.get("h_s", 0.0)) * base * wsum * d_herb + 0.5),
		"ore": floor(float(so.get("o_s", 0.0)) * base * float(loc.get("s_top", 0.0)) / 100.0 * d_ore + 0.5)
	}


## Trade Goods Formula A: [param value] split among the herbs of [param grounds] ({herb, fit}) by w = fit · ω^(rarity − 1),
## in whole base value by largest remainder (ties to the lower herb id), so the parts sum to [param value] exactly.
static func herb_split(gd: GameData, grounds: Array, value: int, blessed: bool = false) -> Dictionary:
	if value <= 0 or grounds.is_empty():
		return {}
	var rw_map: Dictionary = _herb_rw_map(gd)
	var idx: int = 1 if blessed else 0
	var ws := []
	var total: int = 0
	for g in grounds:
		var hid: String = str(g.herb)
		var rw_e: Variant = rw_map.get(hid)
		var w: int = int(round(float(g.fit) * (float((rw_e as Array)[idx]) if rw_e != null else 1.0) * 1000000.0))
		ws.append([hid, w])
		total += w
	return _split_largest_remainder(ws, total, value)


## Trade Goods Formula A for a beast lair or multi-rarity `site_split` site: its [param value] is shared among its
## goods by ω^(rarity − 1), whole base value by largest remainder; any other site keeps its one [param resource].
static func kind_split(gd: GameData, kind: String, resource: String, value: int) -> Dictionary:
	if value <= 0:
		return {resource: value}
	if kind == "beast":
		var entry: Array = _beast_ws_entry(gd)
		if int(entry[1]) > 0:
			return _split_largest_remainder(entry[0] as Array, int(entry[1]), value)
		return {resource: value}
	var sp_v: Variant = _site_split_map(gd).get(resource)
	if sp_v is Array and int((sp_v as Array)[1]) > 0:
		return _split_largest_remainder((sp_v as Array)[0] as Array, int((sp_v as Array)[1]), value)
	return {resource: value}


static func _rf_raw(r: float, floor_v: float) -> float:
	if r >= 0.80:
		return 1.0
	if r >= 0.30:
		return 0.70 + 0.30 * (r - 0.30) / 0.50
	return 0.25 + 0.45 * maxf(0.0, r - floor_v) / (0.30 - floor_v)


## Formula I's reserve factor for r = reserve / reserve_max.
static func reserve_factor(gd: GameData, r: float) -> float:
	return _rf_raw(r, float(_cfg(gd).reserve_floor))


## Formula H for a site at [param place] with its labour factor [param settle_w]: {output, factors}.
static func production(gd: GameData, place: Dictionary, settle_w: float, price_index: float = 1.0) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var site: Dictionary = place.get("site", {})
	if site.is_empty():
		return {"output": 0.0}
	var r_f: float = _rf_raw(float(site.reserve) / maxf(1.0, float(site.reserve_max)), float(cfg.reserve_floor))
	var has_h: bool = str(place.get("holder", "")) != ""
	var owner_w: float = float(
		(
			cfg.owner_w.worked
			if has_h and bool(site.get("worked", true))
			else (cfg.owner_w.rested if has_h else cfg.owner_w.wild)
		)
	)
	var d_f: float = clampf(
		1.0 + float(cfg.demand_elasticity) * (price_index - 1.0), float(cfg.demand_min), float(cfg.demand_max)
	)
	var s_f: float = clampf(float(site.get("scar", 1.0)), 0.0, float(cfg.scar_max))
	var g_f: float = (
		(1.0 + float(site.get("works_prod", 0.0)))
		* (float(cfg.get("spoils_mult", 0.5)) if int(site.get("spoils", 0)) > 0 else 1.0)
	)
	return {
		"output": floor(float(site.base_output) * (r_f * settle_w * owner_w * d_f * s_f * g_f) + 0.5 + 1e-6),
		"r_f": r_f,
		"w_f": settle_w * owner_w,
		"d_f": d_f,
		"s_f": s_f,
		"g_f": g_f
	}


## Formula I: the reserve after a season that extracted [param e].
static func next_reserve(gd: GameData, site: Dictionary, e: float, recover: float) -> float:
	var cfg: Dictionary = _cfg(gd)
	var s: float = float(cfg.sustain_frac) * float(site.base_output)
	var rmax: float = float(site.reserve_max)
	return clampf(
		float(site.reserve) - maxf(0.0, e - s) + recover * rmax * maxf(0.0, 1.0 - e / maxf(s, 0.0001)),
		float(cfg.reserve_floor) * rmax,
		rmax
	)


static func _gp_next_reserve(
	prev_r: float,
	out_v: float,
	base_out: float,
	rmax: float,
	sustain_f: float,
	r_floor: float,
	rec_rate: float,
	dm: float
) -> float:
	var s_b: float = sustain_f * base_out
	var raw_r: float = clampf(
		prev_r - maxf(0.0, out_v - s_b) * dm + rec_rate * rmax * maxf(0.0, 1.0 - out_v / maxf(s_b, 0.0001)),
		r_floor * rmax,
		rmax
	)
	return floor(raw_r * 100.0 + 0.5 + 1e-9) / 100.0


## Invalidates the cached settlement labour grid for [param db] when place visibility/kinds change.
static func invalidate_settle_grid(db: WorldDB) -> void:
	if db != null and _sw_db_id == db.get_instance_id():
		_sw_n_places = -1


static func _ensure_settle_grid(gd: GameData, db: WorldDB, cfg: Dictionary, reach: int) -> void:
	var db_id: int = db.get_instance_id()
	var gid: int = gd.get_instance_id()
	var n_pl: int = db.count("places")
	if (
		_sw_db_id == db_id
		and _sw_gd_id == gid
		and _sw_n_places == n_pl
		and _sw_reach == reach
		and is_instance_id_valid(_sw_db_id)
		and is_same(instance_from_id(_sw_db_id), db)
		and is_instance_id_valid(_sw_gd_id)
		and is_same(instance_from_id(_sw_gd_id), gd)
	):
		return
	var sw_map: Dictionary = cfg.settle_w
	var cell: int = maxi(1, reach)
	var xs := PackedInt32Array()
	var ys := PackedInt32Array()
	var ws := PackedFloat64Array()
	var buckets: Dictionary = {}
	for p in db.all("places"):
		if not p.has("tile") or bool(p.get("hidden", false)):
			continue
		var k: String = str(p.get("kind", ""))
		if not sw_map.has(k):
			continue
		var t: Array = p.tile
		var px: int = int(t[0])
		var py: int = int(t[1])
		var idx: int = xs.size()
		xs.append(px)
		ys.append(py)
		ws.append(float(sw_map[k]))
		var bkey: int = (
			(floori(float(px) / float(cell)) + 1048576) * 2097152 + (floori(float(py) / float(cell)) + 1048576)
		)
		var b_v: Variant = buckets.get(bkey)
		if b_v == null:
			buckets[bkey] = [idx]
		else:
			(b_v as Array).append(idx)
	_sw_db_id = db_id
	_sw_gd_id = gid
	_sw_n_places = n_pl
	_sw_reach = reach
	_sw_cell = cell
	_sw_xs = xs
	_sw_ys = ys
	_sw_ws = ws
	_sw_buckets = buckets


## The labour near a site (Formula H's settle_w): the most developed settlement within settle_reach tiles, or a fixed
## weight for a kind in settle_w_by_kind (beasts are hunted where they live).
static func settle_weight(gd: GameData, db: WorldDB, place: Dictionary) -> float:
	var cfg: Dictionary = _cfg(gd)
	var by_kind: Dictionary = cfg.get("settle_w_by_kind", {})
	if place.has("site") and by_kind.has(str(place.site.get("kind", ""))):
		return float(by_kind[str(place.site.kind)])
	var reach: int = int(cfg.settle_reach)
	var best: float = float(cfg.settle_w.none)
	if not place.has("tile"):
		return best
	_ensure_settle_grid(gd, db, cfg, reach)
	var t: Array = place.tile
	var qx: int = int(t[0])
	var qy: int = int(t[1])
	var cell: int = _sw_cell
	var cbx: int = floori(float(qx) / float(cell))
	var cby: int = floori(float(qy) / float(cell))
	for dx in range(-1, 2):
		var row_base: int = (cbx + dx + 1048576) * 2097152 + (cby + 1048576)
		for dy in range(-1, 2):
			var b_v: Variant = _sw_buckets.get(row_base + dy)
			if b_v == null:
				continue
			for idx in b_v as Array:
				var i: int = int(idx)
				if maxi(absi(_sw_xs[i] - qx), absi(_sw_ys[i] - qy)) <= reach and _sw_ws[i] > best:
					best = _sw_ws[i]
	return best


static func _prepare_native_geo_meta(gd: GameData, geo_bundle: Dictionary) -> bool:
	if geo_bundle.has("mp_native_ok"):
		return bool(geo_bundle["mp_native_ok"])
	var good_gi: Dictionary = geo_bundle.good_gi
	var loc_places: Array = geo_bundle.loc_places
	var hs_places: Array = geo_bundle.hs_places
	var site_places: Array = geo_bundle.site_places
	var sp_raw: Dictionary = _site_split_map(gd)
	var beast_tot: int = int(_beast_ws_entry(gd)[1])
	var ok: bool = int(geo_bundle.n_provs) > 0 and int(geo_bundle.n_goods) > 0
	var loc_dicts: Array = []
	loc_dicts.resize(loc_places.size())
	var hs_dicts: Array = []
	hs_dicts.resize(hs_places.size())
	var site_dicts: Array = []
	site_dicts.resize(site_places.size())
	for i in loc_places.size():
		var loc: Dictionary = (loc_places[i] as Dictionary).local
		loc_dicts[i] = loc
		if not good_gi.has(str(loc.ore)):
			ok = false
			break
		for g in loc.get("herbs", []):
			if not good_gi.has(str((g as Dictionary).herb)):
				ok = false
				break
		if not ok:
			break
	if ok:
		for i in hs_places.size():
			var p: Dictionary = hs_places[i]
			hs_dicts[i] = p.herb_site
			for g in p.get("herb_grounds", []):
				if not good_gi.has(str((g as Dictionary).herb)):
					ok = false
					break
			if not ok:
				break
	if ok:
		for i in site_places.size():
			var s: Dictionary = (site_places[i] as Dictionary).site
			site_dicts[i] = s
			var sk: String = str(s.kind)
			if sk != "linh_thach" and sk != "ore" and sk != "beast" and sk != "special" and sk != "herb":
				ok = false
				break
			if sk != "linh_thach":
				var sr: String = str(s.resource)
				if not ((sk == "beast" and beast_tot > 0) or sp_raw.has(sr)) and not good_gi.has(sr):
					ok = false
					break
	geo_bundle["mp_native_ok"] = ok
	if ok:
		geo_bundle["mp_loc_dicts"] = loc_dicts
		geo_bundle["mp_hs_dicts"] = hs_dicts
		geo_bundle["mp_site_dicts"] = site_dicts
	return ok


static func _pack_site_arrays(
	places: Array,
	dicts: Array,
	res_a: PackedFloat64Array,
	hol_a: PackedByteArray,
	scar_a: PackedFloat64Array,
	wp_a: PackedFloat64Array,
	sp_a: PackedInt32Array
) -> void:
	var n: int = dicts.size()
	if res_a.size() != n:
		res_a.resize(n)
		hol_a.resize(n)
		scar_a.resize(n)
		wp_a.resize(n)
		sp_a.resize(n)
	for i in n:
		var p: Dictionary = places[i]
		var s: Dictionary = dicts[i]
		res_a[i] = float(s["reserve"])
		var h_v: Variant = p.get("holder")
		var has_h: bool = (
			(h_v is String and not (h_v as String).is_empty())
			or (h_v != null and not (h_v is String) and str(h_v) != "")
		)
		if has_h:
			var wk_v: Variant = s.get("worked")
			hol_a[i] = 2 if (wk_v == null or bool(wk_v)) else 1
		else:
			hol_a[i] = 0
		var sc_v: Variant = s.get("scar")
		scar_a[i] = 1.0 if sc_v == null else float(sc_v)
		var wp_v: Variant = s.get("works_prod")
		wp_a[i] = 0.0 if wp_v == null else float(wp_v)
		var sp_v: Variant = s.get("spoils")
		sp_a[i] = 0 if sp_v == null else int(sp_v)


static func _count_region_pop(db: WorldDB, heads_by_region_opt: Variant) -> Dictionary:
	if heads_by_region_opt is Dictionary:
		return heads_by_region_opt as Dictionary
	var pop := {}
	for person in db.living_raw():
		if bool(person.get("alive", false)) and not bool(person.get("is_beast", false)):
			var rid_p: String = str(db.get_record("places", str(person.get("location_id", ""))).get("region_id", ""))
			pop[rid_p] = int(pop.get(rid_p, 0)) + 1
	return pop


static func _season_native(
	gd: GameData,
	db: WorldDB,
	geo_bundle: Dictionary,
	count_people: bool,
	advance: bool,
	heads_by_region_opt: Variant,
	lazy_pv: bool
) -> bool:
	var geo: RefCounted = geo_bundle.geo
	var reg_recs: Array = geo_bundle.reg_recs
	var n_regs: int = reg_recs.size()
	var loc_dicts: Array = geo_bundle.mp_loc_dicts
	var n_loc: int = loc_dicts.size()
	var hs_places: Array = geo_bundle.hs_places
	var hs_dicts: Array = geo_bundle.mp_hs_dicts
	var n_hs: int = hs_dicts.size()
	var site_places: Array = geo_bundle.site_places
	var site_dicts: Array = geo_bundle.mp_site_dicts
	var n_sites: int = site_dicts.size()
	var mp_in: Dictionary = _WorldSimBackend.pack_map_production_inputs(
		{
			"reg_recs": reg_recs,
			"loc_dicts": loc_dicts,
			"hs_places": hs_places,
			"hs_dicts": hs_dicts,
			"site_places": site_places,
			"site_dicts": site_dicts,
		}
	)
	if not mp_in.is_empty():
		_mp_pi_herb = mp_in["reg_pi_herb"] as PackedFloat64Array
		_mp_pi_ore = mp_in["reg_pi_ore"] as PackedFloat64Array
		_mp_pi_beast = mp_in["reg_pi_beast"] as PackedFloat64Array
		_mp_pi_spec = mp_in["reg_pi_spec"] as PackedFloat64Array
		_mp_loc_pop = mp_in["loc_pop"] as PackedFloat64Array
		_mp_hs_reserve = mp_in["hs_reserve"] as PackedFloat64Array
		_mp_hs_holder = mp_in["hs_holder_state"] as PackedByteArray
		_mp_hs_scar = mp_in["hs_scar"] as PackedFloat64Array
		_mp_hs_wprod = mp_in["hs_works_prod"] as PackedFloat64Array
		_mp_hs_spoils = mp_in["hs_spoils"] as PackedInt32Array
		_mp_site_reserve = mp_in["site_reserve"] as PackedFloat64Array
		_mp_site_holder = mp_in["site_holder_state"] as PackedByteArray
		_mp_site_scar = mp_in["site_scar"] as PackedFloat64Array
		_mp_site_wprod = mp_in["site_works_prod"] as PackedFloat64Array
		_mp_site_spoils = mp_in["site_spoils"] as PackedInt32Array
	else:
		if _mp_pi_herb.size() != n_regs:
			_mp_pi_herb.resize(n_regs)
			_mp_pi_ore.resize(n_regs)
			_mp_pi_beast.resize(n_regs)
			_mp_pi_spec.resize(n_regs)
		for ri in n_regs:
			var rpi_v: Variant = (reg_recs[ri] as Dictionary).get("price_index")
			if rpi_v is Dictionary and not (rpi_v as Dictionary).is_empty():
				var rpi: Dictionary = rpi_v as Dictionary
				_mp_pi_herb[ri] = float(rpi.get("herb", 1.0))
				_mp_pi_ore[ri] = float(rpi.get("ore", 1.0))
				_mp_pi_beast[ri] = float(rpi.get("beast", 1.0))
				_mp_pi_spec[ri] = float(rpi.get("special", 1.0))
			else:
				_mp_pi_herb[ri] = 1.0
				_mp_pi_ore[ri] = 1.0
				_mp_pi_beast[ri] = 1.0
				_mp_pi_spec[ri] = 1.0
		if _mp_loc_pop.size() != n_loc:
			_mp_loc_pop.resize(n_loc)
		for i in n_loc:
			_mp_loc_pop[i] = float((loc_dicts[i] as Dictionary).get("pop", 0.0))
		_pack_site_arrays(hs_places, hs_dicts, _mp_hs_reserve, _mp_hs_holder, _mp_hs_scar, _mp_hs_wprod, _mp_hs_spoils)
		_pack_site_arrays(
			site_places, site_dicts, _mp_site_reserve, _mp_site_holder, _mp_site_scar, _mp_site_wprod, _mp_site_spoils
		)
	var mp_res: Dictionary = (
		_WorldSimBackend
		. step_map_production(
			geo,
			{
				"advance": advance,
				"reg_pi_herb": _mp_pi_herb,
				"reg_pi_ore": _mp_pi_ore,
				"reg_pi_beast": _mp_pi_beast,
				"reg_pi_spec": _mp_pi_spec,
				"loc_pop": _mp_loc_pop,
				"hs_reserve": _mp_hs_reserve,
				"hs_holder_state": _mp_hs_holder,
				"hs_scar": _mp_hs_scar,
				"hs_works_prod": _mp_hs_wprod,
				"hs_spoils": _mp_hs_spoils,
				"site_reserve": _mp_site_reserve,
				"site_holder_state": _mp_site_holder,
				"site_scar": _mp_site_scar,
				"site_works_prod": _mp_site_wprod,
				"site_spoils": _mp_site_spoils,
			}
		)
	)
	if mp_res.is_empty():
		return false
	var loc_ore_out: PackedFloat64Array = mp_res.local_last_ore
	var loc_herb_out: PackedFloat64Array = mp_res.local_last_herb
	var hs_out: PackedFloat64Array = mp_res.herb_last_output
	var hs_res_out: PackedFloat64Array = mp_res.herb_reserve
	var s_out: PackedFloat64Array = mp_res.site_last_output
	var s_res_out: PackedFloat64Array = mp_res.site_reserve
	var s_sp_out: PackedInt32Array = mp_res.site_spoils

	if advance and db.count(GreatProjects.TABLE) > 0:
		var gp_drain: Dictionary = GreatProjects.reserve_drain_by_province(gd, db)
		if not gp_drain.is_empty():
			var cfg_gp: Dictionary = _cfg(gd)
			var sustain_gp: float = float(cfg_gp.sustain_frac)
			var r_floor_gp: float = float(cfg_gp.reserve_floor)
			var rec_rates_gp: Dictionary = cfg_gp.recover_rate
			var herb_rec_gp: float = float(rec_rates_gp.herb)
			for i in n_hs:
				var vid_h: String = str((hs_places[i] as Dictionary).get("province_id", ""))
				if gp_drain.has(vid_h):
					var hsg: Dictionary = hs_dicts[i]
					hs_res_out[i] = _gp_next_reserve(
						_mp_hs_reserve[i],
						hs_out[i],
						float(hsg.base_output),
						float(hsg.reserve_max),
						sustain_gp,
						r_floor_gp,
						herb_rec_gp,
						float(gp_drain[vid_h])
					)
			for i in n_sites:
				var s_gp: Dictionary = site_dicts[i]
				var sk_gp: String = str(s_gp.get("kind", ""))
				if sk_gp == "linh_thach":
					continue
				var vid_s: String = str((site_places[i] as Dictionary).get("province_id", ""))
				if gp_drain.has(vid_s):
					s_res_out[i] = _gp_next_reserve(
						_mp_site_reserve[i],
						s_out[i],
						float(s_gp.base_output),
						float(s_gp.reserve_max),
						sustain_gp,
						r_floor_gp,
						float(rec_rates_gp.get(sk_gp, rec_rates_gp.get("ore", 0.0))),
						float(gp_drain[vid_s])
					)

	var rare_kinds: Array = Array(_cfg(gd).get("rare_ground", {}).get("kinds", []))
	var n_goods: int = int(geo_bundle.n_goods)
	var gi_to_good: PackedStringArray = geo_bundle.gi_to_good
	var res_names: PackedStringArray = geo_bundle.res_names
	var n_res: int = res_names.size()
	var terr_names: PackedStringArray = geo_bundle.terr_names
	var n_terrs: int = terr_names.size()
	var reg_v_flat: PackedFloat64Array = mp_res.reg_v_flat
	var reg_v_off: PackedInt32Array = mp_res.reg_v_nz_offsets
	var reg_v_nz: PackedInt32Array = mp_res.reg_v_nz
	var reg_prod_res: PackedFloat64Array = mp_res.reg_prod_res
	var terr_prod_res: PackedFloat64Array = mp_res.terr_prod_res
	var pop: Dictionary = _count_region_pop(db, heads_by_region_opt) if count_people else {}
	var meta: Dictionary = db.get_record("world", "w_meta")

	var wb_params := {
		"lazy_pv": lazy_pv,
		"defer_herbs": lazy_pv,
		"advance": advance,
		"count_people": count_people,
		"loc_dicts": loc_dicts,
		"hs_dicts": hs_dicts,
		"hs_places": hs_places,
		"herb_rw_map": _herb_rw_map(gd),
		"rare_kinds": rare_kinds,
		"site_dicts": site_dicts,
		"reg_recs": reg_recs,
		"meta": meta,
		"pop": pop,
		"loc_ore_out": loc_ore_out,
		"loc_herb_out": loc_herb_out,
		"hs_out": hs_out,
		"hs_res_out": hs_res_out,
		"hs_res_in": _mp_hs_reserve,
		"s_out": s_out,
		"s_res_out": s_res_out,
		"s_res_in": _mp_site_reserve,
		"s_sp_in": _mp_site_spoils,
		"s_sp_out": s_sp_out,
		"n_goods": n_goods,
		"gi_to_good": gi_to_good,
		"res_names": res_names,
		"terr_names": terr_names,
		"reg_v_flat": reg_v_flat,
		"reg_v_off": reg_v_off,
		"reg_v_nz": reg_v_nz,
		"reg_prod_res": reg_prod_res,
		"terr_prod_res": terr_prod_res,
	}
	if lazy_pv and geo_bundle.has("mp_prev_loc_ore") and geo_bundle.has("mp_prev_loc_herb"):
		wb_params["prev_lo"] = geo_bundle.mp_prev_loc_ore
		wb_params["prev_lh"] = geo_bundle.mp_prev_loc_herb
		wb_params["prev_hs"] = geo_bundle.mp_prev_hs_out
		wb_params["prev_so"] = geo_bundle.mp_prev_s_out
	var wb_res: Dictionary = _WorldSimBackend.commit_map_production_writeback(wb_params)
	if not wb_res.is_empty():
		var db_id: int = db.get_instance_id()
		if lazy_pv:
			geo_bundle["mp_prev_loc_ore"] = wb_res["prev_lo"]
			geo_bundle["mp_prev_loc_herb"] = wb_res["prev_lh"]
			geo_bundle["mp_prev_hs_out"] = wb_res["prev_hs"]
			geo_bundle["mp_prev_s_out"] = wb_res["prev_so"]
			if _lazy_herb_state.size() >= 16 and not _lazy_herb_state.has(db_id):
				for old_k in _lazy_herb_state.keys():
					if not is_instance_id_valid(int(old_k)):
						_lazy_herb_state.erase(old_k)
			var st_h: Dictionary = _lazy_herb_state.get(db_id, {}) as Dictionary
			st_h["gd"] = gd
			st_h["geo_bundle"] = geo_bundle
			st_h["loc_dicts"] = loc_dicts
			st_h["hs_dicts"] = hs_dicts
			st_h["hs_places"] = hs_places
			st_h["rare_kinds"] = rare_kinds
			st_h["loc_herb_out"] = loc_herb_out
			st_h["hs_out"] = hs_out
			st_h["dirty"] = true
			_lazy_herb_state[db_id] = st_h
		else:
			geo_bundle.erase("mp_prev_loc_ore")
			geo_bundle.erase("mp_prev_loc_herb")
			_lazy_herb_state.erase(db_id)
		var chg_loc_h: PackedInt32Array = wb_res["changed_loc_herb"] as PackedInt32Array
		for ci in chg_loc_h.size():
			var idx_l: int = chg_loc_h[ci]
			var loc_c: Dictionary = loc_dicts[idx_l]
			loc_c["last_herbs"] = herb_split(gd, loc_c.get("herbs", []), int(loc_herb_out[idx_l]), false)
		var chg_hs_h: PackedInt32Array = wb_res["changed_hs_herb"] as PackedInt32Array
		for ci in chg_hs_h.size():
			var idx_h: int = chg_hs_h[ci]
			var p_c: Dictionary = hs_places[idx_h]
			var hsite_c: Dictionary = hs_dicts[idx_h]
			hsite_c["by_good"] = herb_split(
				gd, p_c.get("herb_grounds", []), int(hs_out[idx_h]), str(p_c.get("kind", "")) in rare_kinds
			)
		Provinces.commit_native_map_production(gd, db, geo_bundle, mp_res, lazy_pv)
		return true

	if lazy_pv:
		var prev_lo: PackedFloat64Array
		var prev_lh: PackedFloat64Array
		var prev_hs: PackedFloat64Array
		var prev_so: PackedFloat64Array
		if geo_bundle.has("mp_prev_loc_ore") and geo_bundle.has("mp_prev_loc_herb"):
			prev_lo = geo_bundle.mp_prev_loc_ore
			prev_lh = geo_bundle.mp_prev_loc_herb
			prev_hs = geo_bundle.mp_prev_hs_out
			prev_so = geo_bundle.mp_prev_s_out
		else:
			prev_lo = PackedFloat64Array()
			prev_lo.resize(n_loc)
			prev_lo.fill(-1.0)
			prev_lh = PackedFloat64Array()
			prev_lh.resize(n_loc)
			prev_lh.fill(-1.0)
			prev_hs = PackedFloat64Array()
			prev_hs.resize(n_hs)
			prev_hs.fill(-1.0)
			prev_so = PackedFloat64Array()
			prev_so.resize(n_sites)
			prev_so.fill(-1.0)
			geo_bundle["mp_prev_loc_ore"] = prev_lo
			geo_bundle["mp_prev_loc_herb"] = prev_lh
			geo_bundle["mp_prev_hs_out"] = prev_hs
			geo_bundle["mp_prev_s_out"] = prev_so
		for i in n_loc:
			if prev_lo[i] != loc_ore_out[i] or prev_lh[i] != loc_herb_out[i]:
				var loc: Dictionary = loc_dicts[i]
				if prev_lo[i] != loc_ore_out[i]:
					loc["last_ore"] = loc_ore_out[i]
					prev_lo[i] = loc_ore_out[i]
				if prev_lh[i] != loc_herb_out[i]:
					loc["last_herbs"] = herb_split(gd, loc.get("herbs", []), int(loc_herb_out[i]), false)
					prev_lh[i] = loc_herb_out[i]
		for i in n_hs:
			var res_chg: bool = advance and hs_res_out[i] != _mp_hs_reserve[i]
			if prev_hs[i] != hs_out[i] or res_chg:
				var hsite: Dictionary = hs_dicts[i]
				if prev_hs[i] != hs_out[i]:
					var p: Dictionary = hs_places[i]
					hsite["last_output"] = hs_out[i]
					hsite["by_good"] = herb_split(
						gd, p.get("herb_grounds", []), int(hs_out[i]), str(p.get("kind", "")) in rare_kinds
					)
					prev_hs[i] = hs_out[i]
				if res_chg:
					hsite["reserve"] = hs_res_out[i]
		for i in n_sites:
			var res_chg: bool = advance and s_res_out[i] != _mp_site_reserve[i]
			var sp_chg: bool = advance and _mp_site_spoils[i] > 0
			if prev_so[i] != s_out[i] or res_chg or sp_chg:
				var s: Dictionary = site_dicts[i]
				if prev_so[i] != s_out[i]:
					s["last_output"] = s_out[i]
					prev_so[i] = s_out[i]
				if res_chg:
					s["reserve"] = s_res_out[i]
				if sp_chg:
					s["spoils"] = s_sp_out[i]
		geo_bundle["mp_prev_loc_ore"] = prev_lo
		geo_bundle["mp_prev_loc_herb"] = prev_lh
		geo_bundle["mp_prev_hs_out"] = prev_hs
		geo_bundle["mp_prev_s_out"] = prev_so
	else:
		geo_bundle.erase("mp_prev_loc_ore")
		geo_bundle.erase("mp_prev_loc_herb")
		for i in n_loc:
			var loc: Dictionary = loc_dicts[i]
			loc["last_herbs"] = herb_split(gd, loc.get("herbs", []), int(loc_herb_out[i]), false)
			loc["last_ore"] = loc_ore_out[i]
		for i in n_hs:
			var p: Dictionary = hs_places[i]
			var hsite: Dictionary = hs_dicts[i]
			hsite["last_output"] = hs_out[i]
			if advance:
				hsite["reserve"] = hs_res_out[i]
			hsite["by_good"] = herb_split(
				gd, p.get("herb_grounds", []), int(hs_out[i]), str(p.get("kind", "")) in rare_kinds
			)
		for i in n_sites:
			var s: Dictionary = site_dicts[i]
			s["last_output"] = s_out[i]
			if advance:
				s["reserve"] = s_res_out[i]
				if _mp_site_spoils[i] > 0:
					s["spoils"] = s_sp_out[i]

	Provinces.commit_native_map_production(gd, db, geo_bundle, mp_res, lazy_pv)
	for ri in n_regs:
		var r: Dictionary = reg_recs[ri]
		var pr_d: Dictionary = (
			(r["production"] as Dictionary) if (lazy_pv and r.get("production") is Dictionary) else {}
		)
		if lazy_pv and r.get("production") is Dictionary:
			pr_d.clear()
		else:
			r["production"] = pr_d
		var pr_base: int = ri * n_res
		for rk in n_res:
			var rv_u: float = reg_prod_res[pr_base + rk]
			if rv_u != 0.0:
				pr_d[res_names[rk]] = rv_u
		var pv_d: Dictionary = (
			(r["production_value"] as Dictionary) if (lazy_pv and r.get("production_value") is Dictionary) else {}
		)
		if lazy_pv and r.get("production_value") is Dictionary:
			pv_d.clear()
		else:
			r["production_value"] = pv_d
		var vg_base: int = ri * n_goods
		for k in range(reg_v_off[ri], reg_v_off[ri + 1]):
			var gi: int = reg_v_nz[k]
			var gv: float = reg_v_flat[vg_base + gi]
			if gv != 0.0:
				pv_d[gi_to_good[gi]] = gv
		if count_people:
			r["population"] = int(pop.get(str(r.id), 0))
	if not meta.is_empty():
		var by_territory := {}
		for ti in n_terrs:
			var tr_d := {}
			var tb: int = ti * n_res
			for rk in n_res:
				var tv_u: float = terr_prod_res[tb + rk]
				if tv_u != 0.0:
					tr_d[res_names[rk]] = tv_u
			if not tr_d.is_empty():
				by_territory[terr_names[ti]] = tr_d
		meta["territory_production"] = by_territory
	return true


static func _add_region_good(value_by_region: Dictionary, rid: String, g: String, gv: float, pv_own: Variant) -> void:
	var vbr: Variant = value_by_region.get(rid)
	if vbr == null:
		vbr = {}
		value_by_region[rid] = vbr
	(vbr as Dictionary)[g] = float((vbr as Dictionary).get(g, 0.0)) + gv
	if pv_own != null:
		(pv_own as Dictionary)[g] = float((pv_own as Dictionary).get(g, 0.0)) + gv


static func _accum_good(
	g: String,
	gi: int,
	gv: float,
	rid: String,
	p_base: int,
	r_base: int,
	pf: Dictionary,
	pf_flat: PackedFloat64Array,
	pf_nz_p: Array,
	reg_v_flat: PackedFloat64Array,
	reg_nz_p: Array,
	value_by_region: Dictionary,
	pv_own: Variant
) -> void:
	if p_base >= 0 and r_base >= 0 and gi >= 0:
		if gv == 0.0:
			return
		var sl: int = p_base + gi
		if pf_flat[sl] == 0.0:
			pf_nz_p.append(gi)
		pf_flat[sl] += gv
		var rsl: int = r_base + gi
		if reg_v_flat[rsl] == 0.0:
			reg_nz_p.append(gi)
		reg_v_flat[rsl] += gv
		if pv_own != null:
			(pv_own as Dictionary)[g] = float((pv_own as Dictionary).get(g, 0.0)) + gv
	else:
		if p_base >= 0 and gv != 0.0:
			pf["ready"] = false
		_add_region_good(value_by_region, rid, g, gv, pv_own)


static func _accum_split(
	keys: PackedStringArray,
	gis: PackedInt32Array,
	vals: PackedFloat64Array,
	parts: Dictionary,
	rid: String,
	p_base: int,
	r_base: int,
	pf: Dictionary,
	pf_flat: PackedFloat64Array,
	pf_nz_p: Array,
	reg_v_flat: PackedFloat64Array,
	reg_nz_p: Array,
	value_by_region: Dictionary,
	pv_own: Variant
) -> void:
	if p_base >= 0 and r_base >= 0 and not parts.is_empty():
		for i in vals.size():
			var gv: float = vals[i]
			if gv == 0.0:
				continue
			_accum_good(
				keys[i],
				gis[i],
				gv,
				rid,
				p_base,
				r_base,
				pf,
				pf_flat,
				pf_nz_p,
				reg_v_flat,
				reg_nz_p,
				value_by_region,
				pv_own
			)
	else:
		for g in parts:
			_add_region_good(value_by_region, rid, str(g), float(parts[g]), pv_own)


static func _site_out_gd(
	p: Dictionary,
	s: Dictionary,
	w: float,
	pi: float,
	r_floor: float,
	ow_w: float,
	ow_r: float,
	ow_wi: float,
	d_el: float,
	d_min: float,
	d_max: float,
	scar_max: float,
	spoils_mult: float
) -> float:
	var rf: float = _rf_raw(float(s.reserve) / maxf(1.0, float(s.reserve_max)), r_floor)
	var has_h: bool = str(p.get("holder", "")) != ""
	var ow: float = ow_w if (has_h and bool(s.get("worked", true))) else (ow_r if has_h else ow_wi)
	var df: float = clampf(1.0 + d_el * (pi - 1.0), d_min, d_max)
	var sf: float = clampf(float(s.get("scar", 1.0)), 0.0, scar_max)
	var gf: float = (1.0 + float(s.get("works_prod", 0.0))) * (spoils_mult if int(s.get("spoils", 0)) > 0 else 1.0)
	return floor(float(s.base_output) * (rf * w * ow * df * sf * gf) + 0.5 + 1e-6)


## One season of the map's production (rules 21-22, 25): every site produces and its reserve moves; the contract per
## region and territory is published on the region records.
static func season(
	gd: GameData,
	db: WorldDB,
	count_people: bool = true,
	advance: bool = true,
	heads_by_region_opt: Variant = null,
	lazy_pv: bool = false
) -> void:
	var per_province: bool = db.count(Provinces.TABLE) > 0
	if per_province and _WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty() and _prepare_native_geo_meta(gd, geo_bundle):
			if _season_native(gd, db, geo_bundle, count_people, advance, heads_by_region_opt, lazy_pv):
				return
	var cfg: Dictionary = _cfg(gd)
	var by_region := {}
	var by_territory := {}
	var value_by_region := {}
	var pf: Dictionary = {}
	var pf_flat := PackedFloat64Array()
	var pf_nz: Array = []
	var pf_good_gi: Dictionary = {}
	var pf_gi_to_good := PackedStringArray()
	var pf_n_goods: int = 0
	var pf_vid_to_pidx: Dictionary = {}
	if per_province:
		pf = Provinces.begin_map_production(gd, db, lazy_pv)
		pf_flat = pf.flat
		pf_nz = pf.nz
		pf_good_gi = pf.good_gi
		pf_gi_to_good = pf.gi_to_good
		pf_n_goods = int(pf.n_goods)
		pf_vid_to_pidx = pf.vid_to_pidx
	var rare_kinds: Array = Array(cfg.get("rare_ground", {}).get("kinds", []))
	var herb_rec_rate: float = float(cfg.recover_rate.herb)
	var unit_vals: Dictionary = cfg.unit_value
	var rec_rates: Dictionary = cfg.recover_rate
	var rw_map: Dictionary = _herb_rw_map(gd)
	var so_cfg: Dictionary = cfg.get("settlement_output", {})
	var h_s_val: float = float(so_cfg.get("h_s", 0.0))
	var o_s_val: float = float(so_cfg.get("o_s", 0.0))
	var d_el: float = float(cfg.demand_elasticity)
	var d_min: float = float(cfg.demand_min)
	var d_max: float = float(cfg.demand_max)
	var r_floor: float = float(cfg.reserve_floor)
	var sustain_f: float = float(cfg.sustain_frac)
	var scar_max: float = float(cfg.scar_max)
	var spoils_mult: float = float(cfg.get("spoils_mult", 0.5))
	var ow_worked: float = float(cfg.owner_w.worked)
	var ow_rested: float = float(cfg.owner_w.rested)
	var ow_wild: float = float(cfg.owner_w.wild)
	var gp_drain_by_prov: Dictionary = (
		GreatProjects.reserve_drain_by_province(gd, db) if (advance and db.count(GreatProjects.TABLE) > 0) else {}
	)
	var has_gp_drain: bool = not gp_drain_by_prov.is_empty()
	var all_regions: Array = db.all("regions")
	var n_regs: int = all_regions.size()
	var reg_pi: Dictionary = {}
	var rid_to_ridx: Dictionary = {}
	var reg_pi_herb := PackedFloat64Array()
	reg_pi_herb.resize(n_regs)
	var reg_pi_ore := PackedFloat64Array()
	reg_pi_ore.resize(n_regs)
	var reg_pi_beast := PackedFloat64Array()
	reg_pi_beast.resize(n_regs)
	var reg_pi_spec := PackedFloat64Array()
	reg_pi_spec.resize(n_regs)
	for ri in n_regs:
		var r: Dictionary = all_regions[ri]
		var rid_r: String = str(r.id)
		rid_to_ridx[rid_r] = ri
		var rpi: Dictionary = r.get("price_index", {})
		reg_pi[rid_r] = rpi
		reg_pi_herb[ri] = float(rpi.get("herb", 1.0))
		reg_pi_ore[ri] = float(rpi.get("ore", 1.0))
		reg_pi_beast[ri] = float(rpi.get("beast", 1.0))
		reg_pi_spec[ri] = float(rpi.get("special", 1.0))
	var use_reg_flat: bool = per_province and pf_n_goods > 0
	var reg_v_flat: PackedFloat64Array = PackedFloat64Array()
	var reg_v_nz: Array = []
	if use_reg_flat:
		var need_sz: int = n_regs * pf_n_goods
		if _reg_v_flat_cache.size() != need_sz:
			_reg_v_flat_cache.resize(need_sz)
			_reg_v_flat_cache.fill(0.0)
		if _reg_v_nz_cache.size() != n_regs:
			_reg_v_nz_cache.resize(n_regs)
			for ri in n_regs:
				_reg_v_nz_cache[ri] = []
		reg_v_flat = _reg_v_flat_cache
		reg_v_nz = _reg_v_nz_cache
	var db_id: int = db.get_instance_id()
	var gid: int = gd.get_instance_id()
	if (
		_season_split_gd_id != gid
		or _season_split_per_prov != per_province
		or _season_split_ngoods != pf_n_goods
		or not is_instance_id_valid(_season_split_gd_id)
		or not is_same(instance_from_id(_season_split_gd_id), gd)
	):
		var beast_entry: Array = _beast_ws_entry(gd)
		var beast_keys_c := PackedStringArray()
		var beast_weights_c := PackedInt64Array()
		var beast_gi_c := PackedInt32Array()
		for e in beast_entry[0] as Array:
			var bk_s: String = str(e[0])
			beast_keys_c.append(bk_s)
			beast_weights_c.append(int(e[1]))
			beast_gi_c.append(int(pf_good_gi.get(bk_s, -1)) if per_province else -1)
		var sp_raw: Dictionary = _site_split_map(gd)
		var site_split_c: Dictionary = {}
		for res_k in sp_raw:
			var spe: Array = sp_raw[res_k] as Array
			var skeys: PackedStringArray = spe[2] as PackedStringArray
			var sgi := PackedInt32Array()
			for ski in skeys.size():
				sgi.append(int(pf_good_gi.get(skeys[ski], -1)) if per_province else -1)
			site_split_c[str(res_k)] = [skeys, spe[3] as PackedInt64Array, int(spe[1]), sgi]
		_season_split_bundle = [beast_keys_c, beast_weights_c, int(beast_entry[1]), beast_gi_c, site_split_c]
		_season_split_gd_id = gid
		_season_split_per_prov = per_province
		_season_split_ngoods = pf_n_goods
	var beast_keys: PackedStringArray = _season_split_bundle[0]
	var beast_weights: PackedInt64Array = _season_split_bundle[1]
	var beast_tot: int = int(_season_split_bundle[2])
	var beast_gi: PackedInt32Array = _season_split_bundle[3]
	var site_split_season: Dictionary = _season_split_bundle[4]

	var n_places: int = db.count("places")
	var pp_entry: Variant = _prod_places_cache.get(db_id)
	var prod_rows: Array
	if (
		pp_entry is Array
		and int((pp_entry as Array)[0]) == n_places
		and bool((pp_entry as Array)[2]) == per_province
		and int((pp_entry as Array)[3]) == pf_n_goods
		and int((pp_entry as Array)[4]) == n_regs
		and int((pp_entry as Array)[5]) == gid
	):
		prod_rows = (pp_entry as Array)[1] as Array
	else:
		prod_rows = []
		for p in db.all("places"):
			var hl: bool = p.has("local")
			var hh: bool = p.has("herb_site")
			var hs: bool = p.has("site")
			if not (hl or hh or hs):
				continue
			var pv_r: Dictionary = Provinces.of_place(gd, db, p) if per_province else {}
			var pidx_p: int = (
				int(pf_vid_to_pidx.get(str(pv_r.id), -1)) if (per_province and not pv_r.is_empty()) else -1
			)
			var sres_gi: int = int(pf_good_gi.get(str(p.site.resource), -1)) if (per_province and hs) else -1
			var land_d: float = LandQi.effective_base_density(p, true)
			var rid_p: String = str(p.get("region_id", ""))
			var ridx_p: int = int(rid_to_ridx.get(rid_p, -1))
			var c_loc_r: Variant = null
			if hl:
				var loc_i: Dictionary = p.local
				var wsum: float = 0.0
				var tot_w: int = 0
				var wk := PackedStringArray()
				var ww := PackedInt64Array()
				var wgi := PackedInt32Array()
				for g in loc_i.get("herbs", []):
					var hid: String = str(g.herb)
					var rw_e: Variant = rw_map.get(hid)
					var rw: float = float((rw_e as Array)[0]) if rw_e != null else 1.0
					var fit_v: float = float(g.fit)
					wsum += fit_v * rw
					var wi: int = int(round(fit_v * rw * 1000000.0))
					wk.append(hid)
					ww.append(wi)
					wgi.append(int(pf_good_gi.get(hid, -1)) if per_province else -1)
					tot_w += wi
				c_loc_r = [
					wsum,
					wk,
					ww,
					tot_w,
					-1,
					{},
					wgi,
					int(pf_good_gi.get(str(loc_i.ore), -1)) if per_province else -1,
					PackedFloat64Array()
				]
			var c_hs_r: Variant = null
			var hw_r: float = -1.0
			if hh:
				var hs_rec_i: Dictionary = p.herb_site
				hw_r = float(hs_rec_i.get("settle_w", -1.0))
				if hw_r < 0.0:
					hw_r = settle_weight(gd, db, p)
				var rw_idx: int = 1 if (str(p.get("kind", "")) in rare_kinds) else 0
				var tot2: int = 0
				var wk2 := PackedStringArray()
				var ww2 := PackedInt64Array()
				var wgi2 := PackedInt32Array()
				for g in p.get("herb_grounds", []):
					var hid2: String = str(g.herb)
					var rw_e2: Variant = rw_map.get(hid2)
					var wi2: int = int(
						round(float(g.fit) * (float((rw_e2 as Array)[rw_idx]) if rw_e2 != null else 1.0) * 1000000.0)
					)
					wk2.append(hid2)
					ww2.append(wi2)
					wgi2.append(int(pf_good_gi.get(hid2, -1)) if per_province else -1)
					tot2 += wi2
				c_hs_r = [wk2, ww2, tot2, -1, {}, wgi2, PackedFloat64Array()]
			var c_sp_r: Variant = null
			var uval_r: float = 1.0
			var rec_r: float = 0.01
			var sk_code: int = -1
			var sw_r: float = -1.0
			if hs:
				var s_rec_i: Dictionary = p.site
				sw_r = float(s_rec_i.get("settle_w", -1.0))
				if sw_r < 0.0:
					sw_r = settle_weight(gd, db, p)
				var sk_i: String = str(s_rec_i.kind)
				var sr_i: String = str(s_rec_i.resource)
				uval_r = float(unit_vals.get(sr_i, 1))
				rec_r = float(rec_rates.get(sk_i, 0.01))
				sk_code = (
					0
					if sk_i == "linh_thach"
					else (
						1
						if sk_i == "ore"
						else (2 if sk_i == "beast" else (3 if sk_i == "special" else (4 if sk_i == "herb" else 5)))
					)
				)
				if sk_code == 2 and beast_tot > 0:
					c_sp_r = [beast_keys, beast_weights, beast_tot, beast_gi, -1, PackedFloat64Array(), {}]
				elif sk_code != 0 and site_split_season.has(sr_i):
					var sse_i: Array = site_split_season[sr_i] as Array
					c_sp_r = [sse_i[0], sse_i[1], int(sse_i[2]), sse_i[3], -1, PackedFloat64Array(), {}]
			prod_rows.append(
				[
					p,
					str(p.id),
					rid_p,
					hl,
					hh,
					hs,
					pv_r,
					land_d,
					pidx_p,
					sres_gi,
					ridx_p,
					c_loc_r,
					c_hs_r,
					c_sp_r,
					uval_r,
					rec_r,
					sk_code,
					hw_r,
					sw_r
				]
			)
		_prod_places_cache[db_id] = [n_places, prod_rows, per_province, pf_n_goods, n_regs, gid]

	var write_pv_own: bool = per_province and not lazy_pv
	# Run local, herb_site, and site passes sequentially in exact match to `world_geo_solver.hpp:403-622`
	# so `pf_nz[pidx]` / `reg_v_nz[ridx]` sparse index order (and downstream float sums) match native bit-for-bit.
	for prow in prod_rows:
		if not bool(prow[3]):
			continue
		var p: Dictionary = prow[0]
		var rid: String = prow[2]
		var ridx_p: int = int(prow[10])
		var r_base: int = ridx_p * pf_n_goods if (use_reg_flat and ridx_p >= 0) else -1
		var reg_nz_p: Array = reg_v_nz[ridx_p] if r_base >= 0 else []
		var pv_rec: Dictionary = prow[6]
		var pv_own: Variant = pv_rec.own_value if (write_pv_own and not pv_rec.is_empty()) else null
		var pidx_p: int = int(prow[8])
		var p_base: int = pidx_p * pf_n_goods if pidx_p >= 0 else -1
		var pf_nz_p: Array = pf_nz[pidx_p] if pidx_p >= 0 else []
		var pi_herb: float = reg_pi_herb[ridx_p] if ridx_p >= 0 else 1.0
		var pi_ore: float = reg_pi_ore[ridx_p] if ridx_p >= 0 else 1.0
		var loc: Dictionary = p.local
		var cl: Array = prow[11] as Array
		var base_l: float = float(loc.get("pop", 0.0)) * LandQi.effective_base_density(p, true)
		var d_herb: float = clampf(1.0 + d_el * (pi_herb - 1.0), d_min, d_max)
		var d_ore: float = clampf(1.0 + d_el * (pi_ore - 1.0), d_min, d_max)
		var lo_hi: int = int(floor(h_s_val * base_l * float(cl[0]) * d_herb + 0.5))
		var lo_ore: float = floor(o_s_val * base_l * float(loc.get("s_top", 0.0)) / 100.0 * d_ore + 0.5)
		var wk_s: PackedStringArray = cl[1] as PackedStringArray
		if int(cl[4]) != lo_hi:
			var hs_d: Dictionary = _split_packed(wk_s, cl[2] as PackedInt64Array, int(cl[3]), lo_hi)
			var hs_v := PackedFloat64Array()
			hs_v.resize(wk_s.size())
			for ki_s in wk_s.size():
				hs_v[ki_s] = float(hs_d.get(wk_s[ki_s], 0.0))
			cl[4] = lo_hi
			cl[5] = hs_d
			cl[8] = hs_v
		loc["last_herbs"] = cl[5]
		loc["last_ore"] = lo_ore
		_accum_split(
			wk_s,
			cl[6] as PackedInt32Array,
			cl[8] as PackedFloat64Array,
			cl[5] as Dictionary,
			rid,
			p_base,
			r_base,
			pf,
			pf_flat,
			pf_nz_p,
			reg_v_flat,
			reg_nz_p,
			value_by_region,
			pv_own
		)
		if lo_ore > 0.0:
			_accum_good(
				str(loc.ore),
				int(cl[7]) if p_base >= 0 else -1,
				lo_ore,
				rid,
				p_base,
				r_base,
				pf,
				pf_flat,
				pf_nz_p,
				reg_v_flat,
				reg_nz_p,
				value_by_region,
				pv_own
			)
	for prow in prod_rows:
		if not bool(prow[4]):
			continue
		var p: Dictionary = prow[0]
		var rid: String = prow[2]
		var ridx_p: int = int(prow[10])
		var r_base: int = ridx_p * pf_n_goods if (use_reg_flat and ridx_p >= 0) else -1
		var reg_nz_p: Array = reg_v_nz[ridx_p] if r_base >= 0 else []
		var pv_rec: Dictionary = prow[6]
		var pv_own: Variant = pv_rec.own_value if (write_pv_own and not pv_rec.is_empty()) else null
		var pidx_p: int = int(prow[8])
		var p_base: int = pidx_p * pf_n_goods if pidx_p >= 0 else -1
		var pf_nz_p: Array = pf_nz[pidx_p] if pidx_p >= 0 else []
		var pi_herb: float = reg_pi_herb[ridx_p] if ridx_p >= 0 else 1.0
		var hsite: Dictionary = p.herb_site
		var hw: float = float(hsite.get("settle_w", -1.0))
		if hw < 0.0:
			hw = float(prow[17])
		var hv: float = _site_out_gd(
			p, hsite, hw, pi_herb, r_floor, ow_worked, ow_rested, ow_wild, d_el, d_min, d_max, scar_max, spoils_mult
		)
		hsite["last_output"] = hv
		if advance:
			var h_dm: float = (
				float(gp_drain_by_prov.get(str(p.get("province_id", "")), 1.0)) if has_gp_drain else 1.0
			)
			hsite["reserve"] = _gp_next_reserve(
				float(hsite.reserve),
				hv,
				float(hsite.base_output),
				float(hsite.reserve_max),
				sustain_f,
				r_floor,
				herb_rec_rate,
				h_dm
			)
		var chs: Array = prow[12] as Array
		var hvi: int = int(hv)
		var wk2_s: PackedStringArray = chs[0] as PackedStringArray
		if int(chs[3]) != hvi:
			var sp_d: Dictionary = _split_packed(wk2_s, chs[1] as PackedInt64Array, int(chs[2]), hvi)
			var sp_v := PackedFloat64Array()
			sp_v.resize(wk2_s.size())
			for ki_h2 in wk2_s.size():
				sp_v[ki_h2] = float(sp_d.get(wk2_s[ki_h2], 0.0))
			chs[3] = hvi
			chs[4] = sp_d
			chs[6] = sp_v
		hsite["by_good"] = chs[4]
		_accum_split(
			wk2_s,
			chs[5] as PackedInt32Array,
			chs[6] as PackedFloat64Array,
			chs[4] as Dictionary,
			rid,
			p_base,
			r_base,
			pf,
			pf_flat,
			pf_nz_p,
			reg_v_flat,
			reg_nz_p,
			value_by_region,
			pv_own
		)
	for prow in prod_rows:
		if not bool(prow[5]):
			continue
		var p: Dictionary = prow[0]
		var rid: String = prow[2]
		var ridx_p: int = int(prow[10])
		var r_base: int = ridx_p * pf_n_goods if (use_reg_flat and ridx_p >= 0) else -1
		var reg_nz_p: Array = reg_v_nz[ridx_p] if r_base >= 0 else []
		var pv_rec: Dictionary = prow[6]
		var pv_own: Variant = pv_rec.own_value if (write_pv_own and not pv_rec.is_empty()) else null
		var pidx_p: int = int(prow[8])
		var p_base: int = pidx_p * pf_n_goods if pidx_p >= 0 else -1
		var pf_nz_p: Array = pf_nz[pidx_p] if pidx_p >= 0 else []
		var pi_herb: float = reg_pi_herb[ridx_p] if ridx_p >= 0 else 1.0
		var pi_ore: float = reg_pi_ore[ridx_p] if ridx_p >= 0 else 1.0
		var site: Dictionary = p.site
		var w: float = float(site.get("settle_w", -1.0))
		if w < 0.0:
			w = float(prow[18])
		var sk_code: int = int(prow[16])
		var sres: String = str(site.resource)
		var s_pi: float = 1.0
		if sk_code != 0 and ridx_p >= 0:
			s_pi = (
				pi_ore
				if sk_code == 1
				else (
					reg_pi_beast[ridx_p]
					if sk_code == 2
					else (
						reg_pi_spec[ridx_p]
						if sk_code == 3
						else (
							pi_herb
							if sk_code == 4
							else float((reg_pi.get(rid, {}) as Dictionary).get(str(site.kind), 1.0))
						)
					)
				)
			)
		var out: float = _site_out_gd(
			p, site, w, s_pi, r_floor, ow_worked, ow_rested, ow_wild, d_el, d_min, d_max, scar_max, spoils_mult
		)
		site["last_output"] = out
		if advance:
			var s_dm: float = (
				float(gp_drain_by_prov.get(str(p.get("province_id", "")), 1.0))
				if (has_gp_drain and sk_code != 0)
				else 1.0
			)
			site["reserve"] = _gp_next_reserve(
				float(site.reserve),
				out,
				float(site.base_output),
				float(site.reserve_max),
				sustain_f,
				r_floor,
				float(prow[15]),
				s_dm
			)
			if int(site.get("spoils", 0)) > 0:
				site["spoils"] = int(site.spoils) - 1
		var br: Variant = by_region.get(rid)
		if br == null:
			br = {}
			by_region[rid] = br
		(br as Dictionary)[sres] = float((br as Dictionary).get(sres, 0.0)) + out
		if sk_code != 0:
			var ivv: int = int(round(out * float(prow[14])))
			var c_sp_v: Variant = prow[13]
			if ivv > 0 and c_sp_v != null:
				var csp: Array = c_sp_v as Array
				var split_keys: PackedStringArray = csp[0]
				if int(csp[4]) != ivv:
					var parts: Dictionary = _split_packed(split_keys, csp[1] as PackedInt64Array, int(csp[2]), ivv)
					var sp_v_arr: PackedFloat64Array = csp[5]
					if sp_v_arr.size() != split_keys.size():
						sp_v_arr.resize(split_keys.size())
					for bi_c in split_keys.size():
						sp_v_arr[bi_c] = float(parts[split_keys[bi_c]])
					csp[4] = ivv
					csp[5] = sp_v_arr
					csp[6] = parts
				_accum_split(
					split_keys,
					csp[3] as PackedInt32Array,
					csp[5] as PackedFloat64Array,
					csp[6] as Dictionary,
					rid,
					p_base,
					r_base,
					pf,
					pf_flat,
					pf_nz_p,
					reg_v_flat,
					reg_nz_p,
					value_by_region,
					pv_own
				)
			else:
				_accum_good(
					sres,
					int(prow[9]) if p_base >= 0 else -1,
					float(ivv),
					rid,
					p_base,
					r_base,
					pf,
					pf_flat,
					pf_nz_p,
					reg_v_flat,
					reg_nz_p,
					value_by_region,
					pv_own
				)
		var t: String = str(p.get("territory", ""))
		if t != "":
			var bt_v: Variant = by_territory.get(t)
			if bt_v == null:
				bt_v = {}
				by_territory[t] = bt_v
			(bt_v as Dictionary)[sres] = float((bt_v as Dictionary).get(sres, 0.0)) + out
	if use_reg_flat:
		for ri in n_regs:
			var rnz: Array = reg_v_nz[ri]
			if rnz.is_empty():
				continue
			var rid_r: String = str((all_regions[ri] as Dictionary).id)
			var dst_v: Variant = value_by_region.get(rid_r)
			var dst: Dictionary = {} if dst_v == null else (dst_v as Dictionary)
			if dst_v == null:
				value_by_region[rid_r] = dst
			var rb: int = ri * pf_n_goods
			for gi_v in rnz:
				var gi_i: int = int(gi_v)
				var rv_f: float = reg_v_flat[rb + gi_i]
				reg_v_flat[rb + gi_i] = 0.0
				if rv_f != 0.0:
					dst[pf_gi_to_good[gi_i]] = rv_f
			rnz.clear()
	var pop: Dictionary = _count_region_pop(db, heads_by_region_opt) if count_people else {}
	for r in all_regions:
		var rid_r: String = str(r.id)
		r["production"] = by_region.get(rid_r, {})
		r["production_value"] = value_by_region.get(rid_r, {})
		if count_people:
			r["population"] = int(pop.get(rid_r, 0))
	var meta: Dictionary = db.get_record("world", "w_meta")
	if not meta.is_empty():
		meta["territory_production"] = by_territory
