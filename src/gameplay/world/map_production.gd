class_name MapProduction
extends RefCounted

## Resource sites, production and reserves (design/gdd/travel-map.md rules 19-22 and 25, Formulas H, I and L). A site
## is a place of a site kind (map_resources.json); WorldBuilder gives it its resource, grade, base output and start
## reserve ([method init_site]); every season the world tick runs [method season]: each site produces Formula H's
## amount, its reserve moves by Formula I, and the production contract (totals per region and territory, with the
## population) is published on the region records for Regional Economy & Trade (#43), which does not exist yet: until
## it does, nothing consumes the production and the Market works as built (rule 25).
##
## Usage:
## [codeblock]
## MapProduction.season(gd, db)   # once a season
## print(db.get_record("regions", "r3").production)
## [/codeblock]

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

static var _herb_rw_cache: Dictionary = {}   # gd_id -> {herb_id: [rw_normal, rw_blessed]}
static var _beast_ws_cache: Dictionary = {}  # gd_id -> [ws, total]
static var _site_split_cache: Dictionary = {} # gd_id -> {resource: [ws, total, keys_packed, weights_packed]}
static var _prod_places_cache: Dictionary = {} # db_id -> [count_places, prod_rows, per_province, pf_n_goods, n_regs, gd_id]
static var _season_split_gd_id: int = 0
static var _season_split_per_prov: bool = false
static var _season_split_ngoods: int = -1
static var _season_split_bundle: Array = []   # [beast_keys, beast_weights, beast_tot, beast_gi, site_split_season]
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
	if _sw_db_id == db_id:
		_sw_db_id = 0
		_sw_gd_id = 0
		_sw_n_places = -1
		_sw_reach = -1
		_sw_xs.clear()
		_sw_ys.clear()
		_sw_ws.clear()
		_sw_buckets.clear()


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
		var hid: String = str(h.id)
		var rar: int = int(h.get("rarity", 1))
		var p_n: float = pow(omega, rar - 1)
		var p_b: float = 1.0 if rar >= rare_min else p_n
		m[hid] = [p_n, p_b]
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
		for res_key in (raw as Dictionary):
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


static func _split_largest_remainder(ws: Array, total: int, value: int) -> Dictionary:
	var out := {}
	if total <= 0 or value <= 0:
		return out
	var n: int = ws.size()
	var rem_v := PackedInt64Array()
	var rem_k := PackedStringArray()
	rem_v.resize(n)
	rem_k.resize(n)
	var given: int = 0
	for i in n:
		var e: Array = ws[i]
		var k: String = str(e[0])
		var prod: int = value * int(e[1])
		var part: int = prod / total
		out[k] = part
		given += part
		rem_v[i] = prod % total
		rem_k[i] = k
	var left: int = value - given
	if left <= 0:
		return out
	# Partial selection sort for the top `left` remainders (zero Callable allocation)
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


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(DATA_FILE)


## Rule 20: the resource a site yields: {resource, kind}. An authored resource (a mine's name, a lair's or special
## site's good) takes its kind from map_resources.json's resource_kind (ore when unlisted); otherwise the land decides
## between linh thạch and its top element's ore.
static func site_resource(gd: GameData, place: Dictionary) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	if str(place.get("resource", "")) != "":   # authored by the mine's name (user decision 2026-11-20)
		var r: String = str(place.resource)
		return {"resource": r, "kind": str(cfg.get("resource_kind", {}).get(r, "ore"))}
	var shares: Dictionary = place.get("qi", {}).get("shares", {})
	var land: float = float(place.get("qi", {}).get("land_density", place.get("density", 1.0)))
	var em: float = float(shares.get("tho", 0.0)) + float(shares.get("kim", 0.0))
	if str(place.get("site_kind", place.get("kind", ""))) == "spirit_vein" or (land >= float(cfg.linh_thach_density_min) and em >= float(cfg.linh_thach_shares_min)):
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
	var land: float = float(place.get("qi", {}).get("land_density", place.get("density", 1.0)))
	var grade: String = "small"
	for g in cfg.grade_by_density:
		if land >= float(g[0]):
			grade = str(g[1])
			break
	if cfg.site_grade_value.has(str(place.get("site_grade", ""))):   # an authored start grade (provinces-v2: minor)
		grade = str(place.site_grade)
	var base: float = float(cfg.site_grade_value[grade]) * float(cfg.kind_value_mult[res.kind]) / maxf(1.0, float(cfg.unit_value.get(res.resource, 1)))
	var rmax: float = float(cfg.reserve_seasons) * base
	var choices: Array = cfg.reserve_start_choices
	return {"resource": res.resource, "kind": res.kind, "grade": grade, "base_output": snappedf(base, 0.01),
		"reserve_max": snappedf(rmax, 0.01), "reserve": snappedf(rmax * float(choices[clampi(pick, 0, choices.size() - 1)]), 0.01),
		"worked": true, "last_output": 0.0}


## A herb site on a place that holds herb grounds (Travel & Map rule 20's herb ground kind; Trade Goods rule 5): its
## Formula H value of herbs a season by its grade (land density), shared among the grounds' herbs by Trade Goods
## Formula A ([method herb_split]); reserve and recovery as any site.
static func init_herb_site(gd: GameData, place: Dictionary, pick: int) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var land: float = float(place.get("qi", {}).get("land_density", place.get("density", 1.0)))
	var grade: String = "small"
	for g in cfg.grade_by_density:
		if land >= float(g[0]):
			grade = str(g[1])
			break
	if cfg.site_grade_value.has(str(place.get("site_grade", ""))):   # an authored start grade (provinces-v2: minor)
		grade = str(place.site_grade)
	var base: float = float(cfg.site_grade_value[grade]) * float(cfg.kind_value_mult.herb)
	var rmax: float = float(cfg.reserve_seasons) * base
	var choices: Array = cfg.reserve_start_choices
	return {"resource": "herb", "kind": "herb", "grade": grade, "base_output": snappedf(base, 0.01),
		"reserve_max": snappedf(rmax, 0.01), "reserve": snappedf(rmax * float(choices[clampi(pick, 0, choices.size() - 1)]), 0.01),
		"worked": true, "last_output": 0.0}


## Formula H2's record for a settlement: its population P = w_size · livability, the herbs that fit it ([param herbs],
## {herb, fit}) and the ore of its strongest base element with that element's share.
static func init_local(gd: GameData, place: Dictionary, herbs: Array) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var so: Dictionary = cfg.get("settlement_output", {})
	var liv: float = float(place.get("livability", 0.0))
	if liv <= 0.0:   # places the map tools laid without a livability (sect seats, history sites) count as average land
		liv = float(so.get("livability_default", 1.0))
	var pop: float = float(so.get("w_size", {}).get(str(place.get("kind", "")), 0.0)) * liv
	var shares: Dictionary = place.get("qi", {}).get("shares", {})
	var top: String = ""
	for e in ["moc", "hoa", "tho", "kim", "thuy"]:
		if top == "" or float(shares.get(e, 0.0)) > float(shares.get(top, 0.0)):
			top = e
	return {"pop": snappedf(pop, 0.001), "herbs": herbs, "ore": str(cfg.ore_by_element.get(top, "tinh_thiet")),
		"s_top": float(shares.get(top, 0.0)), "last_herbs": {}, "last_ore": 0.0}


## Formula H2: a settlement's herb value and ore value this season, before the split among herbs, times D_f.
static func local_output(gd: GameData, db: WorldDB, place: Dictionary) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var so: Dictionary = cfg.get("settlement_output", {})
	var loc: Dictionary = place.get("local", {})
	var rw_map: Dictionary = _herb_rw_map(gd)
	var land: float = float(place.get("qi", {}).get("land_density", place.get("density", 1.0)))
	var wsum: float = 0.0
	for g in loc.get("herbs", []):
		var rw_e: Variant = rw_map.get(str(g.herb))
		var rw: float = float((rw_e as Array)[0]) if rw_e != null else 1.0
		wsum += float(g.fit) * rw
	var base: float = float(loc.get("pop", 0.0)) * land
	var el: float = float(cfg.demand_elasticity)
	var dmin: float = float(cfg.demand_min)
	var dmax: float = float(cfg.demand_max)
	var pi: Dictionary = db.get_record("regions", str(place.get("region_id", ""))).get("price_index", {})
	var d_herb: float = clampf(1.0 + el * (float(pi.get("herb", 1.0)) - 1.0), dmin, dmax)
	var d_ore: float = clampf(1.0 + el * (float(pi.get("ore", 1.0)) - 1.0), dmin, dmax)
	return {"herb": floor(float(so.get("h_s", 0.0)) * base * wsum * d_herb + 0.5),
		"ore": floor(float(so.get("o_s", 0.0)) * base * float(loc.get("s_top", 0.0)) / 100.0 * d_ore + 0.5)}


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
		var rw: float = float((rw_e as Array)[idx]) if rw_e != null else 1.0
		var w: int = int(round(float(g.fit) * rw * 1000000.0))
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
		var total: int = int(entry[1])
		if total <= 0:
			return {resource: value}
		return _split_largest_remainder(entry[0] as Array, total, value)
	var sp_map: Dictionary = _site_split_map(gd)
	var sp_v: Variant = sp_map.get(resource)
	if sp_v is Array:
		var sp_e: Array = sp_v as Array
		var stot: int = int(sp_e[1])
		if stot > 0:
			return _split_largest_remainder(sp_e[0] as Array, stot, value)
	return {resource: value}


## Formula I's reserve factor for r = reserve / reserve_max.
static func reserve_factor(gd: GameData, r: float) -> float:
	var floor_v: float = float(_cfg(gd).reserve_floor)
	if r >= 0.80:
		return 1.0
	if r >= 0.30:
		return 0.70 + 0.30 * (r - 0.30) / 0.50
	return 0.25 + 0.45 * maxf(0.0, r - floor_v) / (0.30 - floor_v)


## Formula H for a site at [param place] with its labour factor [param settle_w]: {output, factors}.
static func production(gd: GameData, place: Dictionary, settle_w: float, price_index: float = 1.0) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var site: Dictionary = place.get("site", {})
	if site.is_empty():
		return {"output": 0.0}
	var r: float = float(site.reserve) / maxf(1.0, float(site.reserve_max))
	var r_f: float = reserve_factor(gd, r)
	var owner_w: float = float(cfg.owner_w.worked if str(place.get("holder", "")) != "" and bool(site.get("worked", true)) else (cfg.owner_w.rested if str(place.get("holder", "")) != "" else cfg.owner_w.wild))
	var d_f: float = clampf(1.0 + float(cfg.demand_elasticity) * (price_index - 1.0), float(cfg.demand_min), float(cfg.demand_max))
	var s_f: float = clampf(float(site.get("scar", 1.0)), 0.0, float(cfg.scar_max))
	var g_f: float = 1.0 + float(site.get("works_prod", 0.0))
	if int(site.get("spoils", 0)) > 0:   # Sects F9: a captured site produces at spoils_mult while its spoils last
		g_f *= float(cfg.get("spoils_mult", 0.5))
	var mult: float = r_f * settle_w * owner_w * d_f * s_f * g_f   # no prod_mult_cap (user decision 2026-11-24)
	return {"output": floor(float(site.base_output) * mult + 0.5 + 1e-6), "r_f": r_f, "w_f": settle_w * owner_w, "d_f": d_f, "s_f": s_f, "g_f": g_f}


# Formula H's price_index for a site of [param kind]: its region's local price of the kind (Regional Economy & Trade
# rule 11), 1.0 for linh thach and before the markets have ticked.
static func _price_index(db: WorldDB, place: Dictionary, kind: String) -> float:
	if kind == "linh_thach":
		return 1.0
	return float(db.get_record("regions", str(place.get("region_id", ""))).get("price_index", {}).get(kind, 1.0))


## Formula I: the reserve after a season that extracted [param e].
static func next_reserve(gd: GameData, site: Dictionary, e: float, recover: float) -> float:
	var cfg: Dictionary = _cfg(gd)
	var s: float = float(cfg.sustain_frac) * float(site.base_output)
	var rmax: float = float(site.reserve_max)
	var rr: float = float(site.reserve) - maxf(0.0, e - s) + recover * rmax * maxf(0.0, 1.0 - e / maxf(s, 0.0001))
	return clampf(rr, float(cfg.reserve_floor) * rmax, rmax)


## Invalidates the cached settlement labour grid for [param db] when place visibility/kinds change.
static func invalidate_settle_grid(db: WorldDB) -> void:
	if db == null:
		return
	if _sw_db_id == db.get_instance_id():
		_sw_n_places = -1


static func _ensure_settle_grid(gd: GameData, db: WorldDB, cfg: Dictionary, reach: int) -> void:
	var db_id: int = db.get_instance_id()
	var gid: int = gd.get_instance_id()
	var n_pl: int = db.count("places")
	if _sw_db_id == db_id and _sw_gd_id == gid and _sw_n_places == n_pl and _sw_reach == reach \
			and is_instance_id_valid(_sw_db_id) and is_same(instance_from_id(_sw_db_id), db) \
			and is_instance_id_valid(_sw_gd_id) and is_same(instance_from_id(_sw_gd_id), gd):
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
		var bx: int = floori(float(px) / float(cell))
		var by: int = floori(float(py) / float(cell))
		var bkey: int = (bx + 1048576) * 2097152 + (by + 1048576)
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
	var xs: PackedInt32Array = _sw_xs
	var ys: PackedInt32Array = _sw_ys
	var ws: PackedFloat64Array = _sw_ws
	var buckets: Dictionary = _sw_buckets
	for dx in range(-1, 2):
		var row_base: int = (cbx + dx + 1048576) * 2097152 + (cby + 1048576)
		for dy in range(-1, 2):
			var b_v: Variant = buckets.get(row_base + dy)
			if b_v == null:
				continue
			for idx in (b_v as Array):
				var i: int = int(idx)
				if maxi(absi(xs[i] - qx), absi(ys[i] - qy)) <= reach:
					var w: float = ws[i]
					if w > best:
						best = w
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
		var p: Dictionary = loc_places[i]
		var loc: Dictionary = p.local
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
			var p: Dictionary = site_places[i]
			var s: Dictionary = p.site
			site_dicts[i] = s
			var sk: String = str(s.kind)
			if sk != "linh_thach" and sk != "ore" and sk != "beast" and sk != "special" and sk != "herb":
				ok = false
				break
			if sk != "linh_thach":
				var sr: String = str(s.resource)
				var has_split: bool = (sk == "beast" and beast_tot > 0) or sp_raw.has(sr)
				if not has_split and not good_gi.has(sr):
					ok = false
					break
	geo_bundle["mp_native_ok"] = ok
	if ok:
		geo_bundle["mp_loc_dicts"] = loc_dicts
		geo_bundle["mp_hs_dicts"] = hs_dicts
		geo_bundle["mp_site_dicts"] = site_dicts
	return ok


static func _season_native(
		gd: GameData,
		db: WorldDB,
		geo_bundle: Dictionary,
		count_people: bool,
		advance: bool,
		heads_by_region_opt: Variant,
		lazy_pv: bool) -> bool:
	var geo: RefCounted = geo_bundle.geo
	var reg_recs: Array = geo_bundle.reg_recs
	var n_regs: int = reg_recs.size()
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

	var loc_dicts: Array = geo_bundle.mp_loc_dicts
	var n_loc: int = loc_dicts.size()
	if _mp_loc_pop.size() != n_loc:
		_mp_loc_pop.resize(n_loc)
	for i in n_loc:
		_mp_loc_pop[i] = float((loc_dicts[i] as Dictionary).get("pop", 0.0))

	var hs_places: Array = geo_bundle.hs_places
	var hs_dicts: Array = geo_bundle.mp_hs_dicts
	var n_hs: int = hs_dicts.size()
	if _mp_hs_reserve.size() != n_hs:
		_mp_hs_reserve.resize(n_hs)
		_mp_hs_holder.resize(n_hs)
		_mp_hs_scar.resize(n_hs)
		_mp_hs_wprod.resize(n_hs)
		_mp_hs_spoils.resize(n_hs)
	for i in n_hs:
		var p: Dictionary = hs_places[i]
		var hsite: Dictionary = hs_dicts[i]
		_mp_hs_reserve[i] = float(hsite["reserve"])
		var h_v: Variant = p.get("holder")
		var has_h: bool = (h_v is String and not (h_v as String).is_empty()) or (h_v != null and not (h_v is String) and str(h_v) != "")
		if has_h:
			var wk_v: Variant = hsite.get("worked")
			_mp_hs_holder[i] = 2 if (wk_v == null or bool(wk_v)) else 1
		else:
			_mp_hs_holder[i] = 0
		var sc_v: Variant = hsite.get("scar")
		_mp_hs_scar[i] = 1.0 if sc_v == null else float(sc_v)
		var wp_v: Variant = hsite.get("works_prod")
		_mp_hs_wprod[i] = 0.0 if wp_v == null else float(wp_v)
		var sp_v: Variant = hsite.get("spoils")
		_mp_hs_spoils[i] = 0 if sp_v == null else int(sp_v)

	var site_places: Array = geo_bundle.site_places
	var site_dicts: Array = geo_bundle.mp_site_dicts
	var n_sites: int = site_dicts.size()
	if _mp_site_reserve.size() != n_sites:
		_mp_site_reserve.resize(n_sites)
		_mp_site_holder.resize(n_sites)
		_mp_site_scar.resize(n_sites)
		_mp_site_wprod.resize(n_sites)
		_mp_site_spoils.resize(n_sites)
	for i in n_sites:
		var p: Dictionary = site_places[i]
		var s: Dictionary = site_dicts[i]
		_mp_site_reserve[i] = float(s["reserve"])
		var h_v: Variant = p.get("holder")
		var has_h: bool = (h_v is String and not (h_v as String).is_empty()) or (h_v != null and not (h_v is String) and str(h_v) != "")
		if has_h:
			var wk_v: Variant = s.get("worked")
			_mp_site_holder[i] = 2 if (wk_v == null or bool(wk_v)) else 1
		else:
			_mp_site_holder[i] = 0
		var sc_v: Variant = s.get("scar")
		_mp_site_scar[i] = 1.0 if sc_v == null else float(sc_v)
		var wp_v: Variant = s.get("works_prod")
		_mp_site_wprod[i] = 0.0 if wp_v == null else float(wp_v)
		var sp_v: Variant = s.get("spoils")
		_mp_site_spoils[i] = 0 if sp_v == null else int(sp_v)

	var mp_params := {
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
	var mp_res: Dictionary = _WorldSimBackend.step_map_production(geo, mp_params)
	if mp_res.is_empty():
		return false

	var loc_ore_out: PackedFloat64Array = mp_res.local_last_ore
	var hs_out: PackedFloat64Array = mp_res.herb_last_output
	var hs_res_out: PackedFloat64Array = mp_res.herb_reserve
	var s_out: PackedFloat64Array = mp_res.site_last_output
	var s_res_out: PackedFloat64Array = mp_res.site_reserve
	var s_sp_out: PackedInt32Array = mp_res.site_spoils

	# Great Projects (`linh_mach_cu` Living Vein Irrigation): cut excess reserve drain above sustain_frac
	# on non-linh_thach sites & herb sites in provinces with a completed `linh_mach_cu` (strictly excluding `linh_thach`, AC-GP-11).
	if advance and db.count(GreatProjects.TABLE) > 0:
		var gp_drain_by_prov: Dictionary = GreatProjects.reserve_drain_by_province(gd, db)
		if not gp_drain_by_prov.is_empty():
			var cfg_gp: Dictionary = _cfg(gd)
			var sustain_gp: float = float(cfg_gp.sustain_frac)
			var r_floor_gp: float = float(cfg_gp.reserve_floor)
			var herb_rec_gp: float = float(cfg_gp.recover_rate.herb)
			var rec_rates_gp: Dictionary = cfg_gp.recover_rate
			for i in n_hs:
				var p_h: Dictionary = hs_places[i]
				var vid_h: String = str(p_h.get("province_id", ""))
				if gp_drain_by_prov.has(vid_h):
					var dm_h: float = float(gp_drain_by_prov[vid_h])
					var hsite_gp: Dictionary = hs_dicts[i]
					var hs_b: float = sustain_gp * float(hsite_gp.base_output)
					var hrm: float = float(hsite_gp.reserve_max)
					var hv_g: float = hs_out[i]
					var hrr_g: float = _mp_hs_reserve[i] - maxf(0.0, hv_g - hs_b) * dm_h + herb_rec_gp * hrm * maxf(0.0, 1.0 - hv_g / maxf(hs_b, 0.0001))
					hs_res_out[i] = snappedf(clampf(hrr_g, r_floor_gp * hrm, hrm), 0.01)
			for i in n_sites:
				var s_gp: Dictionary = site_dicts[i]
				var sk_gp: String = str(s_gp.get("kind", ""))
				if sk_gp == "linh_thach":
					continue
				var p_s: Dictionary = site_places[i]
				var vid_s: String = str(p_s.get("province_id", ""))
				if gp_drain_by_prov.has(vid_s):
					var dm_s: float = float(gp_drain_by_prov[vid_s])
					var ss_b: float = sustain_gp * float(s_gp.base_output)
					var srm: float = float(s_gp.reserve_max)
					var sv_g: float = s_out[i]
					var rec_s: float = float(rec_rates_gp.get(sk_gp, rec_rates_gp.get("ore", 0.0)))
					var srr_g: float = _mp_site_reserve[i] - maxf(0.0, sv_g - ss_b) * dm_s + rec_s * srm * maxf(0.0, 1.0 - sv_g / maxf(ss_b, 0.0001))
					s_res_out[i] = snappedf(clampf(srr_g, r_floor_gp * srm, srm), 0.01)

	if lazy_pv:
		var loc_herb_out: PackedFloat64Array = mp_res.local_last_herb
		var rare_kinds: Array = Array(_cfg(gd).get("rare_ground", {}).get("kinds", []))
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
			prev_lo = PackedFloat64Array(); prev_lo.resize(n_loc); prev_lo.fill(-1.0)
			prev_lh = PackedFloat64Array(); prev_lh.resize(n_loc); prev_lh.fill(-1.0)
			prev_hs = PackedFloat64Array(); prev_hs.resize(n_hs); prev_hs.fill(-1.0)
			prev_so = PackedFloat64Array(); prev_so.resize(n_sites); prev_so.fill(-1.0)
			geo_bundle["mp_prev_loc_ore"] = prev_lo
			geo_bundle["mp_prev_loc_herb"] = prev_lh
			geo_bundle["mp_prev_hs_out"] = prev_hs
			geo_bundle["mp_prev_s_out"] = prev_so
		for i in n_loc:
			var lo_v: float = loc_ore_out[i]
			var lh_v: float = loc_herb_out[i]
			if prev_lo[i] != lo_v or prev_lh[i] != lh_v:
				var loc: Dictionary = loc_dicts[i]
				if prev_lo[i] != lo_v:
					loc["last_ore"] = lo_v
					prev_lo[i] = lo_v
				if prev_lh[i] != lh_v:
					loc["last_herbs"] = herb_split(gd, loc.get("herbs", []), int(lh_v), false)
					prev_lh[i] = lh_v
		for i in n_hs:
			var ho_v: float = hs_out[i]
			var res_chg: bool = advance and hs_res_out[i] != _mp_hs_reserve[i]
			if prev_hs[i] != ho_v or res_chg:
				var hsite: Dictionary = hs_dicts[i]
				if prev_hs[i] != ho_v:
					var p: Dictionary = hs_places[i]
					hsite["last_output"] = ho_v
					hsite["by_good"] = herb_split(gd, p.get("herb_grounds", []), int(ho_v), str(p.get("kind", "")) in rare_kinds)
					prev_hs[i] = ho_v
				if res_chg:
					hsite["reserve"] = hs_res_out[i]
		for i in n_sites:
			var so_v: float = s_out[i]
			var res_chg: bool = advance and s_res_out[i] != _mp_site_reserve[i]
			var sp_chg: bool = advance and _mp_site_spoils[i] > 0
			if prev_so[i] != so_v or res_chg or sp_chg:
				var s: Dictionary = site_dicts[i]
				if prev_so[i] != so_v:
					s["last_output"] = so_v
					prev_so[i] = so_v
				if res_chg:
					s["reserve"] = s_res_out[i]
				if sp_chg:
					s["spoils"] = s_sp_out[i]
	else:
		geo_bundle.erase("mp_prev_loc_ore")
		geo_bundle.erase("mp_prev_loc_herb")
		var loc_herb_out: PackedFloat64Array = mp_res.local_last_herb
		var rare_kinds: Array = Array(_cfg(gd).get("rare_ground", {}).get("kinds", []))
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
			hsite["by_good"] = herb_split(gd, p.get("herb_grounds", []), int(hs_out[i]), str(p.get("kind", "")) in rare_kinds)
		for i in n_sites:
			var s: Dictionary = site_dicts[i]
			s["last_output"] = s_out[i]
			if advance:
				s["reserve"] = s_res_out[i]
				if _mp_site_spoils[i] > 0:
					s["spoils"] = s_sp_out[i]

	Provinces.commit_native_map_production(gd, db, geo_bundle, mp_res, lazy_pv)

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

	var pop := {}
	if count_people:
		if heads_by_region_opt is Dictionary:
			pop = heads_by_region_opt as Dictionary
		else:
			for person in db.living_raw():
				if bool(person.get("alive", false)) and not bool(person.get("is_beast", false)):
					var rid_p: String = str(db.get_record("places", str(person.get("location_id", ""))).get("region_id", ""))
					pop[rid_p] = int(pop.get(rid_p, 0)) + 1

	for ri in n_regs:
		var r: Dictionary = reg_recs[ri]
		var pr_d: Dictionary
		if lazy_pv and r.get("production") is Dictionary:
			pr_d = r["production"] as Dictionary
			pr_d.clear()
		else:
			pr_d = {}
			r["production"] = pr_d
		var pr_base: int = ri * n_res
		for rk in n_res:
			var rv_u: float = reg_prod_res[pr_base + rk]
			if rv_u != 0.0:
				pr_d[res_names[rk]] = rv_u
		var pv_d: Dictionary
		if lazy_pv and r.get("production_value") is Dictionary:
			pv_d = r["production_value"] as Dictionary
			pv_d.clear()
		else:
			pv_d = {}
			r["production_value"] = pv_d
		var vo0: int = reg_v_off[ri]
		var vo1: int = reg_v_off[ri + 1]
		var vg_base: int = ri * n_goods
		for k in range(vo0, vo1):
			var gi: int = reg_v_nz[k]
			var gv: float = reg_v_flat[vg_base + gi]
			if gv != 0.0:
				pv_d[gi_to_good[gi]] = gv
		if count_people:
			r["population"] = int(pop.get(str(r.id), 0))

	var meta: Dictionary = db.get_record("world", "w_meta")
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


## One season of the map's production (rules 21-22, 25): every site produces and its reserve moves; the contract per
## region and territory is published on the region records ("production": {resource: units} of the sites' resources;
## "production_value": {good: base value} of every non-money good, herbs included, Formula L's value_lt; with
## [param advance] false the contract is published without moving the reserves (world generation's preview); and with
## [param count_people] the "population", counted once a year by the tick).
static func season(gd: GameData, db: WorldDB, count_people: bool = true, advance: bool = true, heads_by_region_opt: Variant = null, lazy_pv: bool = false) -> void:
	var per_province: bool = db.count(Provinces.TABLE) > 0   # ADR-0008: the same values, by province too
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
	var gp_drain_by_prov: Dictionary = GreatProjects.reserve_drain_by_province(gd, db) if (advance and db.count(GreatProjects.TABLE) > 0) else {}
	var has_gp_drain: bool = not gp_drain_by_prov.is_empty()
	# Precompute per-region price index and flat index (~40 regions)
	var all_regions: Array = db.all("regions")
	var n_regs: int = all_regions.size()
	var reg_pi: Dictionary = {}
	var rid_to_ridx: Dictionary = {}
	var reg_pi_herb := PackedFloat64Array(); reg_pi_herb.resize(n_regs)
	var reg_pi_ore := PackedFloat64Array(); reg_pi_ore.resize(n_regs)
	var reg_pi_beast := PackedFloat64Array(); reg_pi_beast.resize(n_regs)
	var reg_pi_spec := PackedFloat64Array(); reg_pi_spec.resize(n_regs)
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
	var reg_v_flat: PackedFloat64Array
	var reg_v_nz: Array
	var use_reg_flat: bool = per_province and pf_n_goods > 0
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
	else:
		reg_v_flat = PackedFloat64Array()
		reg_v_nz = []
	var db_id: int = db.get_instance_id()
	var gid: int = gd.get_instance_id()
	if _season_split_gd_id != gid or _season_split_per_prov != per_province or _season_split_ngoods != pf_n_goods \
			or not is_instance_id_valid(_season_split_gd_id) or not is_same(instance_from_id(_season_split_gd_id), gd):
		var beast_entry: Array = _beast_ws_entry(gd)
		var beast_ws: Array = beast_entry[0] as Array
		var beast_tot_c: int = int(beast_entry[1])
		var beast_keys_c := PackedStringArray()
		var beast_weights_c := PackedInt64Array()
		var beast_gi_c := PackedInt32Array()
		for e in beast_ws:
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
		_season_split_bundle = [beast_keys_c, beast_weights_c, beast_tot_c, beast_gi_c, site_split_c]
		_season_split_gd_id = gid
		_season_split_per_prov = per_province
		_season_split_ngoods = pf_n_goods
	var beast_keys: PackedStringArray = _season_split_bundle[0]
	var beast_weights: PackedInt64Array = _season_split_bundle[1]
	var beast_tot: int = int(_season_split_bundle[2])
	var beast_gi: PackedInt32Array = _season_split_bundle[3]
	var site_split_season: Dictionary = _season_split_bundle[4]

	# Cache ONLY producing places (skip ~500 non-producing places each season!) with inline split memos on each row
	var n_places: int = db.count("places")
	var pp_entry: Variant = _prod_places_cache.get(db_id)
	var prod_rows: Array
	if pp_entry is Array and int((pp_entry as Array)[0]) == n_places and bool((pp_entry as Array)[2]) == per_province and int((pp_entry as Array)[3]) == pf_n_goods and int((pp_entry as Array)[4]) == n_regs and int((pp_entry as Array)[5]) == gid:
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
			var pidx_p: int = int(pf_vid_to_pidx.get(str(pv_r.id), -1)) if (per_province and not pv_r.is_empty()) else -1
			var sres_gi: int = int(pf_good_gi.get(str(p.site.resource), -1)) if (per_province and hs) else -1
			var land_d: float = float(p.get("qi", {}).get("land_density", p.get("density", 1.0)))
			var rid_p: String = str(p.get("region_id", ""))
			var ridx_p: int = int(rid_to_ridx.get(rid_p, -1))
			var c_loc_r: Variant = null
			if hl:
				var loc_i: Dictionary = p.local
				var wsum: float = 0.0
				var wk := PackedStringArray()
				var ww := PackedInt64Array()
				var wgi := PackedInt32Array()
				var tot_w: int = 0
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
				var ore_gi: int = int(pf_good_gi.get(str(loc_i.ore), -1)) if per_province else -1
				c_loc_r = [wsum, wk, ww, tot_w, -1, {}, wgi, ore_gi, PackedFloat64Array()]
			var c_hs_r: Variant = null
			if hh:
				var blessed: bool = str(p.get("kind", "")) in rare_kinds
				var rw_idx: int = 1 if blessed else 0
				var wk2 := PackedStringArray()
				var ww2 := PackedInt64Array()
				var wgi2 := PackedInt32Array()
				var tot2: int = 0
				for g in p.get("herb_grounds", []):
					var hid2: String = str(g.herb)
					var rw_e2: Variant = rw_map.get(hid2)
					var rw2: float = float((rw_e2 as Array)[rw_idx]) if rw_e2 != null else 1.0
					var wi2: int = int(round(float(g.fit) * rw2 * 1000000.0))
					wk2.append(hid2)
					ww2.append(wi2)
					wgi2.append(int(pf_good_gi.get(hid2, -1)) if per_province else -1)
					tot2 += wi2
				c_hs_r = [wk2, ww2, tot2, -1, {}, wgi2, PackedFloat64Array()]
			var c_sp_r: Variant = null
			var uval_r: float = 1.0
			var rec_r: float = 0.01
			var sk_code: int = -1
			if hs:
				var s_rec_i: Dictionary = p.site
				var sk_i: String = str(s_rec_i.kind)
				var sr_i: String = str(s_rec_i.resource)
				uval_r = float(unit_vals.get(sr_i, 1))
				rec_r = float(rec_rates.get(sk_i, 0.01))
				sk_code = 0 if sk_i == "linh_thach" else (1 if sk_i == "ore" else (2 if sk_i == "beast" else (3 if sk_i == "special" else (4 if sk_i == "herb" else 5))))
				if sk_code == 2 and beast_tot > 0:
					c_sp_r = [beast_keys, beast_weights, beast_tot, beast_gi, -1, PackedFloat64Array(), {}]
				elif sk_code != 0 and site_split_season.has(sr_i):
					var sse_i: Array = site_split_season[sr_i] as Array
					c_sp_r = [sse_i[0], sse_i[1], int(sse_i[2]), sse_i[3], -1, PackedFloat64Array(), {}]
			prod_rows.append([p, str(p.id), rid_p, hl, hh, hs, pv_r, land_d, pidx_p, sres_gi, ridx_p, c_loc_r, c_hs_r, c_sp_r, uval_r, rec_r, sk_code])
		_prod_places_cache[db_id] = [n_places, prod_rows, per_province, pf_n_goods, n_regs, gid]

	var write_pv_own: bool = per_province and not lazy_pv
	for prow in prod_rows:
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
		if bool(prow[3]):   # Formula H2: the settlement's fields and diggings
			var loc: Dictionary = p.local
			var cl: Array = prow[11] as Array
			var land: float = float(prow[7])
			var base_l: float = float(loc.get("pop", 0.0)) * land
			var d_herb: float = clampf(1.0 + d_el * (pi_herb - 1.0), d_min, d_max)
			var d_ore: float = clampf(1.0 + d_el * (pi_ore - 1.0), d_min, d_max)
			var lo_herb: float = floor(h_s_val * base_l * float(cl[0]) * d_herb + 0.5)
			var lo_ore: float = floor(o_s_val * base_l * float(loc.get("s_top", 0.0)) / 100.0 * d_ore + 0.5)
			var lo_hi: int = int(lo_herb)
			var hs: Dictionary
			var hs_vals: PackedFloat64Array
			if int(cl[4]) == lo_hi:
				hs = cl[5] as Dictionary
				hs_vals = cl[8] as PackedFloat64Array
			else:
				var wk_s: PackedStringArray = cl[1] as PackedStringArray
				hs = _split_packed(wk_s, cl[2] as PackedInt64Array, int(cl[3]), lo_hi)
				hs_vals = PackedFloat64Array()
				hs_vals.resize(wk_s.size())
				for ki_s in wk_s.size():
					hs_vals[ki_s] = float(hs.get(wk_s[ki_s], 0.0))
				cl[4] = lo_hi
				cl[5] = hs
				cl[8] = hs_vals
			loc["last_herbs"] = hs
			loc["last_ore"] = lo_ore
			if p_base >= 0 and r_base >= 0 and not hs.is_empty():
				var wgi_l: PackedInt32Array = cl[6]
				var wk_l: PackedStringArray = cl[1]
				for ki_l in hs_vals.size():
					var gv: float = hs_vals[ki_l]
					if gv == 0.0:
						continue
					var gi_l: int = wgi_l[ki_l]
					if gi_l >= 0:
						var sl_l: int = p_base + gi_l
						var pf_prev: float = pf_flat[sl_l]
						if pf_prev == 0.0:
							pf_nz_p.append(gi_l)
						pf_flat[sl_l] = pf_prev + gv
						var rsl_l: int = r_base + gi_l
						var rv_prev: float = reg_v_flat[rsl_l]
						if rv_prev == 0.0:
							reg_nz_p.append(gi_l)
						reg_v_flat[rsl_l] = rv_prev + gv
						if pv_own != null:
							var g_l: String = wk_l[ki_l]
							(pv_own as Dictionary)[g_l] = float((pv_own as Dictionary).get(g_l, 0.0)) + gv
					else:
						pf["ready"] = false
						var g_l2: String = wk_l[ki_l]
						var vbr_fb: Variant = value_by_region.get(rid)
						if vbr_fb == null:
							vbr_fb = {}
							value_by_region[rid] = vbr_fb
						(vbr_fb as Dictionary)[g_l2] = float((vbr_fb as Dictionary).get(g_l2, 0.0)) + gv
						if pv_own != null:
							(pv_own as Dictionary)[g_l2] = float((pv_own as Dictionary).get(g_l2, 0.0)) + gv
			else:
				var vbr: Variant = value_by_region.get(rid)
				if vbr == null:
					vbr = {}
					value_by_region[rid] = vbr
				var vbr_d: Dictionary = vbr as Dictionary
				for g in hs:
					var gv: float = float(hs[g])
					vbr_d[g] = float(vbr_d.get(g, 0.0)) + gv
					if pv_own != null:
						(pv_own as Dictionary)[g] = float((pv_own as Dictionary).get(g, 0.0)) + gv
			if lo_ore > 0.0:
				var ogi: int = int(cl[7]) if p_base >= 0 else -1
				if p_base >= 0 and r_base >= 0 and ogi >= 0:
					var sl_o: int = p_base + ogi
					var pf_po: float = pf_flat[sl_o]
					if pf_po == 0.0:
						pf_nz_p.append(ogi)
					pf_flat[sl_o] = pf_po + lo_ore
					var rsl_o: int = r_base + ogi
					var rv_po: float = reg_v_flat[rsl_o]
					if rv_po == 0.0:
						reg_nz_p.append(ogi)
					reg_v_flat[rsl_o] = rv_po + lo_ore
					if pv_own != null:
						var og_s: String = str(loc.ore)
						(pv_own as Dictionary)[og_s] = float((pv_own as Dictionary).get(og_s, 0.0)) + lo_ore
				else:
					if p_base >= 0:
						pf["ready"] = false
					var og: String = str(loc.ore)
					var vbr2: Variant = value_by_region.get(rid)
					if vbr2 == null:
						vbr2 = {}
						value_by_region[rid] = vbr2
					(vbr2 as Dictionary)[og] = float((vbr2 as Dictionary).get(og, 0.0)) + lo_ore
					if pv_own != null:
						(pv_own as Dictionary)[og] = float((pv_own as Dictionary).get(og, 0.0)) + lo_ore
		if bool(prow[4]):
			var hsite: Dictionary = p.herb_site
			var hw: float = float(hsite.get("settle_w", -1.0))
			if hw < 0.0:
				hw = settle_weight(gd, db, p)
				hsite["settle_w"] = hw
			var h_r: float = float(hsite.reserve) / maxf(1.0, float(hsite.reserve_max))
			var h_rf: float = 1.0 if h_r >= 0.80 else (0.70 + 0.30 * (h_r - 0.30) / 0.50 if h_r >= 0.30 else 0.25 + 0.45 * maxf(0.0, h_r - r_floor) / (0.30 - r_floor))
			var h_has_holder: bool = str(p.get("holder", "")) != ""
			var h_ow: float = ow_worked if (h_has_holder and bool(hsite.get("worked", true))) else (ow_rested if h_has_holder else ow_wild)
			var h_df: float = clampf(1.0 + d_el * (pi_herb - 1.0), d_min, d_max)
			var h_sf: float = clampf(float(hsite.get("scar", 1.0)), 0.0, scar_max)
			var h_gf: float = 1.0 + float(hsite.get("works_prod", 0.0))
			if int(hsite.get("spoils", 0)) > 0:
				h_gf *= spoils_mult
			var hv: float = floor(float(hsite.base_output) * (h_rf * hw * h_ow * h_df * h_sf * h_gf) + 0.5 + 1e-6)
			hsite["last_output"] = hv
			if advance:
				var hs_base: float = sustain_f * float(hsite.base_output)
				var hrmax: float = float(hsite.reserve_max)
				var h_dm: float = float(gp_drain_by_prov.get(str(p.get("province_id", "")), 1.0)) if has_gp_drain else 1.0
				var hrr: float = float(hsite.reserve) - maxf(0.0, hv - hs_base) * h_dm + herb_rec_rate * hrmax * maxf(0.0, 1.0 - hv / maxf(hs_base, 0.0001))
				hsite["reserve"] = snappedf(clampf(hrr, r_floor * hrmax, hrmax), 0.01)
			var chs: Array = prow[12] as Array
			var hvi: int = int(hv)
			var split: Dictionary
			var sp_vals: PackedFloat64Array
			if int(chs[3]) == hvi:
				split = chs[4] as Dictionary
				sp_vals = chs[6] as PackedFloat64Array
			else:
				var wk2_s: PackedStringArray = chs[0] as PackedStringArray
				split = _split_packed(wk2_s, chs[1] as PackedInt64Array, int(chs[2]), hvi)
				sp_vals = PackedFloat64Array()
				sp_vals.resize(wk2_s.size())
				for ki_h2 in wk2_s.size():
					sp_vals[ki_h2] = float(split.get(wk2_s[ki_h2], 0.0))
				chs[3] = hvi
				chs[4] = split
				chs[6] = sp_vals
			hsite["by_good"] = split
			if p_base >= 0 and r_base >= 0 and not split.is_empty():
				var wk_h: PackedStringArray = chs[0]
				var wgi_h: PackedInt32Array = chs[5]
				for ki_h in sp_vals.size():
					var sv: float = sp_vals[ki_h]
					if sv == 0.0:
						continue
					var gi_h: int = wgi_h[ki_h]
					if gi_h >= 0:
						var sl_h: int = p_base + gi_h
						var pf_ph: float = pf_flat[sl_h]
						if pf_ph == 0.0:
							pf_nz_p.append(gi_h)
						pf_flat[sl_h] = pf_ph + sv
						var rsl_h: int = r_base + gi_h
						var rv_ph: float = reg_v_flat[rsl_h]
						if rv_ph == 0.0:
							reg_nz_p.append(gi_h)
						reg_v_flat[rsl_h] = rv_ph + sv
						if pv_own != null:
							var g_h: String = wk_h[ki_h]
							(pv_own as Dictionary)[g_h] = float((pv_own as Dictionary).get(g_h, 0.0)) + sv
					else:
						pf["ready"] = false
						var g_h2: String = wk_h[ki_h]
						var hbr_fb: Variant = value_by_region.get(rid)
						if hbr_fb == null:
							hbr_fb = {}
							value_by_region[rid] = hbr_fb
						(hbr_fb as Dictionary)[g_h2] = float((hbr_fb as Dictionary).get(g_h2, 0.0)) + sv
						if pv_own != null:
							(pv_own as Dictionary)[g_h2] = float((pv_own as Dictionary).get(g_h2, 0.0)) + sv
			else:
				var hbr: Variant = value_by_region.get(rid)
				if hbr == null:
					hbr = {}
					value_by_region[rid] = hbr
				var hbr_d: Dictionary = hbr as Dictionary
				for g in split:
					var sv: float = float(split[g])
					hbr_d[g] = float(hbr_d.get(g, 0.0)) + sv
					if pv_own != null:
						(pv_own as Dictionary)[g] = float((pv_own as Dictionary).get(g, 0.0)) + sv
		if not bool(prow[5]):
			continue
		var site: Dictionary = p.site
		var w: float = float(site.get("settle_w", -1.0))
		if w < 0.0:
			w = settle_weight(gd, db, p)
			site["settle_w"] = w
		var sk_code: int = int(prow[16])
		var sres: String = str(site.resource)
		var s_r: float = float(site.reserve) / maxf(1.0, float(site.reserve_max))
		var s_rf: float = 1.0 if s_r >= 0.80 else (0.70 + 0.30 * (s_r - 0.30) / 0.50 if s_r >= 0.30 else 0.25 + 0.45 * maxf(0.0, s_r - r_floor) / (0.30 - r_floor))
		var s_has_holder: bool = str(p.get("holder", "")) != ""
		var s_ow: float = ow_worked if (s_has_holder and bool(site.get("worked", true))) else (ow_rested if s_has_holder else ow_wild)
		var s_pi: float = 1.0
		if sk_code != 0 and ridx_p >= 0:
			s_pi = pi_ore if sk_code == 1 else (reg_pi_beast[ridx_p] if sk_code == 2 else (reg_pi_spec[ridx_p] if sk_code == 3 else (pi_herb if sk_code == 4 else float((reg_pi.get(rid, {}) as Dictionary).get(str(site.kind), 1.0)))))
		var s_df: float = clampf(1.0 + d_el * (s_pi - 1.0), d_min, d_max)
		var s_sf: float = clampf(float(site.get("scar", 1.0)), 0.0, scar_max)
		var s_gf: float = 1.0 + float(site.get("works_prod", 0.0))
		if int(site.get("spoils", 0)) > 0:
			s_gf *= spoils_mult
		var out: float = floor(float(site.base_output) * (s_rf * w * s_ow * s_df * s_sf * s_gf) + 0.5 + 1e-6)
		site["last_output"] = out
		if advance:
			var ss_base: float = sustain_f * float(site.base_output)
			var srmax: float = float(site.reserve_max)
			# Strictly exclude `linh_thach` (`sk_code == 0`, AC-GP-11 / growth_skip_kinds).
			var s_dm: float = (float(gp_drain_by_prov.get(str(p.get("province_id", "")), 1.0)) if (has_gp_drain and sk_code != 0) else 1.0)
			var srr: float = float(site.reserve) - maxf(0.0, out - ss_base) * s_dm + float(prow[15]) * srmax * maxf(0.0, 1.0 - out / maxf(ss_base, 0.0001))
			site["reserve"] = snappedf(clampf(srr, r_floor * srmax, srmax), 0.01)
			if int(site.get("spoils", 0)) > 0:
				site["spoils"] = int(site.spoils) - 1
		var br: Variant = by_region.get(rid)
		if br == null:
			br = {}
			by_region[rid] = br
		(br as Dictionary)[sres] = float((br as Dictionary).get(sres, 0.0)) + out
		if sk_code != 0:
			var vv: float = out * float(prow[14])
			var ivv: int = int(round(vv))
			var c_sp_v: Variant = prow[13]
			if ivv > 0 and c_sp_v != null:
				var csp: Array = c_sp_v as Array
				var split_keys: PackedStringArray = csp[0]
				var split_gi: PackedInt32Array = csp[3]
				var sp_v_arr: PackedFloat64Array
				var parts: Dictionary
				if int(csp[4]) == ivv:
					sp_v_arr = csp[5]
					parts = csp[6]
				else:
					parts = _split_packed(split_keys, csp[1] as PackedInt64Array, int(csp[2]), ivv)
					sp_v_arr = csp[5]
					var sn_sp: int = split_keys.size()
					if sp_v_arr.size() != sn_sp:
						sp_v_arr.resize(sn_sp)
					for bi_c in sn_sp:
						sp_v_arr[bi_c] = float(parts[split_keys[bi_c]])
					csp[4] = ivv
					csp[5] = sp_v_arr
					csp[6] = parts
				if p_base >= 0 and r_base >= 0:
					for bi in sp_v_arr.size():
						var pv_g: float = sp_v_arr[bi]
						if pv_g == 0.0:
							continue
						var gi_b: int = split_gi[bi]
						if gi_b >= 0:
							var sl_b: int = p_base + gi_b
							var pf_pb: float = pf_flat[sl_b]
							if pf_pb == 0.0:
								pf_nz_p.append(gi_b)
							pf_flat[sl_b] = pf_pb + pv_g
							var rsl_b: int = r_base + gi_b
							var rv_pb: float = reg_v_flat[rsl_b]
							if rv_pb == 0.0:
								reg_nz_p.append(gi_b)
							reg_v_flat[rsl_b] = rv_pb + pv_g
							if pv_own != null:
								var g_b: String = split_keys[bi]
								(pv_own as Dictionary)[g_b] = float((pv_own as Dictionary).get(g_b, 0.0)) + pv_g
						else:
							pf["ready"] = false
							var g_b2: String = split_keys[bi]
							var rbr_fb: Variant = value_by_region.get(rid)
							if rbr_fb == null:
								rbr_fb = {}
								value_by_region[rid] = rbr_fb
							(rbr_fb as Dictionary)[g_b2] = float((rbr_fb as Dictionary).get(g_b2, 0.0)) + pv_g
							if pv_own != null:
								(pv_own as Dictionary)[g_b2] = float((pv_own as Dictionary).get(g_b2, 0.0)) + pv_g
				else:
					var rbr: Variant = value_by_region.get(rid)
					if rbr == null:
						rbr = {}
						value_by_region[rid] = rbr
					var rbr_d: Dictionary = rbr as Dictionary
					for g in parts:
						var pv_g: float = float(parts[g])
						rbr_d[g] = float(rbr_d.get(g, 0.0)) + pv_g
						if pv_own != null:
							(pv_own as Dictionary)[g] = float((pv_own as Dictionary).get(g, 0.0)) + pv_g
			else:
				var pv_g: float = float(ivv)
				var gi_s: int = int(prow[9]) if p_base >= 0 else -1
				if p_base >= 0 and r_base >= 0 and gi_s >= 0:
					if pv_g != 0.0:
						var sl_s: int = p_base + gi_s
						var pf_ps: float = pf_flat[sl_s]
						if pf_ps == 0.0:
							pf_nz_p.append(gi_s)
						pf_flat[sl_s] = pf_ps + pv_g
						var rsl_s: int = r_base + gi_s
						var rv_ps: float = reg_v_flat[rsl_s]
						if rv_ps == 0.0:
							reg_nz_p.append(gi_s)
						reg_v_flat[rsl_s] = rv_ps + pv_g
						if pv_own != null:
							(pv_own as Dictionary)[sres] = float((pv_own as Dictionary).get(sres, 0.0)) + pv_g
				else:
					if p_base >= 0 and pv_g != 0.0:
						pf["ready"] = false
					var rbr2: Variant = value_by_region.get(rid)
					if rbr2 == null:
						rbr2 = {}
						value_by_region[rid] = rbr2
					(rbr2 as Dictionary)[sres] = float((rbr2 as Dictionary).get(sres, 0.0)) + pv_g
					if pv_own != null:
						(pv_own as Dictionary)[sres] = float((pv_own as Dictionary).get(sres, 0.0)) + pv_g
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
			var dst: Dictionary
			if dst_v == null:
				dst = {}
				value_by_region[rid_r] = dst
			else:
				dst = dst_v as Dictionary
			var rb: int = ri * pf_n_goods
			for gi_v in rnz:
				var gi_i: int = int(gi_v)
				var rsl_d: int = rb + gi_i
				var rv_f: float = reg_v_flat[rsl_d]
				reg_v_flat[rsl_d] = 0.0
				if rv_f != 0.0:
					dst[pf_gi_to_good[gi_i]] = rv_f
			rnz.clear()
	var pop := {}
	if count_people:
		if heads_by_region_opt is Dictionary:
			pop = heads_by_region_opt as Dictionary
		else:
			for person in db.living_raw():
				if bool(person.get("alive", false)) and not bool(person.get("is_beast", false)):
					var rid: String = str(db.get_record("places", str(person.get("location_id", ""))).get("region_id", ""))
					pop[rid] = int(pop.get(rid, 0)) + 1
	for r in all_regions:
		var rid_r: String = str(r.id)
		r["production"] = by_region.get(rid_r, {})
		r["production_value"] = value_by_region.get(rid_r, {})
		if count_people:
			r["population"] = int(pop.get(rid_r, 0))
	var meta: Dictionary = db.get_record("world", "w_meta")
	if not meta.is_empty():
		meta["territory_production"] = by_territory
