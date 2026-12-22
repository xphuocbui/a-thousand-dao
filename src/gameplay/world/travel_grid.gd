class_name TravelGrid
extends RefCounted

## Travel across the continent's tiles (design/gdd/travel-map.md rules 9-13, Formulas D and E). Every tile has a
## mode and a cost: a road or trunk-road tile is walked at road speed with c_t = 1 + r_share * (c_wild - 1); a sea-lane
## tile is sailed at sea speed; a river or lake tile is boated, downstream or upstream by the elevation step; any
## other land tile is wilderness at c_wild (the land parts' biome costs by share, water parts walked around); sea
## tiles off the lanes are impassable. Flight (Foundation Establishment and up) ignores terrain at its realm's speed.
## A trip is the quickest tile path (AStarGrid2D), and its time is Formula D's sum over the tiles, divided by the
## speed factor.
##
## Formula E: each season of a trip (a stretch) draws at most one encounter, with chance
## 1 - exp(-sum h[d_t] * m_mode * dt_t) over the stretch's tiles.
##
## The grid is built once per game data ([method of]); it reads [ContinentGrid] (biome mix, ROAD, FEAT river bit,
## ELEV, the qi layer's danger) and travel_rules.json.
##
## Usage:
## [codeblock]
## var tg := TravelGrid.of(gd)
## var trip: Dictionary = tg.trip(Vector2i(147, 95), Vector2i(244, 206), "ground", 1.2)
## print(trip.seasons, " seasons, ", trip.by_mode)
## [/codeblock]

const RULES_FILE := "travel_rules"
const MODE_NONE := 0
const MODE_WILD := 1
const MODE_ROAD := 2
const MODE_RIVER := 3
const MODE_SEA := 4
const MODE_NAMES := ["none", "wilderness", "road", "river", "sea", "flight"]
const RIVER_BIT := 8
const _MAX_CACHE_ENTRIES := 8
const _MAX_GROUND_DIST_CACHE := 8192

static var _cache: Dictionary = {}
static var _cache_order: Array[String] = []

## Problems found while building; empty when travel by tile is usable.
var errors: PackedStringArray = []
var width: int = 0
var height: int = 0
var _rules: Dictionary
var _grid: ContinentGrid
var _mode: PackedByteArray
var _cost: PackedFloat32Array
var _danger: PackedByteArray
var _hazard: PackedFloat32Array
var _elev: PackedInt32Array
var _main_biome: PackedInt32Array
var _regn_tile: PackedInt32Array
var _ground: AStarGrid2D
var _air: AStarGrid2D
var _safe_ground: AStarGrid2D = null
var _safe_ground_hz_w: float = -1.0
var _unit: float = 1.0
var _regions: Dictionary = {}
var _ground_dist_cache: Dictionary = {}


static func _cache_key(gd: GameData) -> String:
	return WorldCacheBin.travel_grid_mem_key(gd)


## The travel grid of [param gd]'s continent, built once and cached by content key (map/grid/travel rules);
## null when the continent has no grid.
static func of(gd: GameData) -> TravelGrid:
	var key: String = _cache_key(gd)
	if _cache.has(key):
		return _cache[key]
	var tg := TravelGrid.new()
	tg.build(gd, key)
	if _cache_order.size() >= _MAX_CACHE_ENTRIES:
		_cache.erase(_cache_order.pop_front())
	_cache[key] = tg
	_cache_order.append(key)
	return tg


## Returns the minimum ground seasons-per-tile unit used to normalize A* edge weights.
func min_tile_unit() -> float:
	return _unit


## Exports static continent arrays and metadata for binary disk caching via [WorldCacheBin].
func export_cache_payload() -> Dictionary:
	return {
		"w": width,
		"h": height,
		"unit": _unit,
		"mode": _mode,
		"cost": _cost,
		"danger": _danger,
		"hazard": _hazard,
		"elev": _elev,
		"main_biome": _main_biome,
		"regn_tile": _regn_tile,
		"regions": _regions,
	}


## Validates and imports static continent arrays from a cached [WorldCacheBin] [param payload],
## rebuilding A* graphs against the current rules. Returns `true` on success.
func import_cache_payload(payload: Dictionary) -> bool:
	if not _rules.has("speed"):
		return false
	var w: int = int(payload.get("w", 0))
	var h: int = int(payload.get("h", 0))
	var n: int = w * h
	if w <= 0 or h <= 0:
		return false
	var mode_v: Variant = payload.get("mode", null)
	var cost_v: Variant = payload.get("cost", null)
	var danger_v: Variant = payload.get("danger", null)
	var hazard_v: Variant = payload.get("hazard", null)
	var elev_v: Variant = payload.get("elev", null)
	var main_v: Variant = payload.get("main_biome", null)
	var regn_v: Variant = payload.get("regn_tile", null)
	var regions_v: Variant = payload.get("regions", null)
	if (
		not (mode_v is PackedByteArray)
		or (mode_v as PackedByteArray).size() != n
		or not (cost_v is PackedFloat32Array)
		or (cost_v as PackedFloat32Array).size() != n
		or not (danger_v is PackedByteArray)
		or (danger_v as PackedByteArray).size() != n
		or not (hazard_v is PackedFloat32Array)
		or (hazard_v as PackedFloat32Array).size() != n
		or not (elev_v is PackedInt32Array)
		or (elev_v as PackedInt32Array).size() != n
		or not (main_v is PackedInt32Array)
		or (main_v as PackedInt32Array).size() != n
		or not (regn_v is PackedInt32Array)
		or (regn_v as PackedInt32Array).size() != n
		or not (regions_v is Dictionary)
	):
		return false
	width = w
	height = h
	_unit = float(payload.get("unit", 1.0))
	_mode = mode_v as PackedByteArray
	_cost = cost_v as PackedFloat32Array
	_danger = danger_v as PackedByteArray
	_hazard = hazard_v as PackedFloat32Array
	_elev = elev_v as PackedInt32Array
	_main_biome = main_v as PackedInt32Array
	_regn_tile = regn_v as PackedInt32Array
	_regions = regions_v as Dictionary
	_grid = null
	_ground = WorldCacheBin.build_ground_astar(w, h, _mode, _cost, _rules, _unit)
	_air = WorldCacheBin.new_astar(w, h)
	_safe_ground = null
	_safe_ground_hz_w = -1.0
	_ground_dist_cache.clear()
	return true


func _new_astar() -> AStarGrid2D:
	return WorldCacheBin.new_astar(width, height)


## Populates this travel grid's terrain modes, tile costs, hazards, and A* graphs from [param gd].
func build(gd: GameData, mem_key: String = "") -> void:
	_rules = gd.file(RULES_FILE).duplicate(true)
	var disk_key: String = WorldCacheBin.travel_grid_fingerprint(gd, mem_key if not mem_key.is_empty() else _cache_key(gd))
	if not disk_key.is_empty() and WorldCacheBin.try_load_travel_grid(self, disk_key):
		return
	_grid = ContinentGrid.from_continent(gd)
	if not _grid.errors.is_empty():
		errors.append_array(_grid.errors)
		return
	width = _grid.width
	height = _grid.height
	var n: int = width * height
	_mode.resize(n)
	_cost.resize(n)
	_danger.resize(n)
	_hazard.resize(n)
	_elev.resize(n)
	var hz: Array = _rules.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var bcost: Dictionary = _rules.biome_cost
	var cont_data: Dictionary = gd.file(ContinentData.DATA_FILE)
	var names := {}
	var legend: Dictionary = cont_data.get("legend", {}).get("biome_ids", {})
	for k in legend:
		names[int(k)] = str(legend[k]).to_lower().replace(" ", "_")
	var share_r: float = float(_rules.road_terrain_share)
	var sp: Dictionary = _rules.speed
	var sp_lut := PackedFloat64Array([1.0, float(sp.wilderness), float(sp.road), float(sp.river_up), float(sp.sea)])
	_unit = 1.0 / maxf(float(sp.sea), float(sp.river_down))
	_ground = _new_astar()
	var place_tile_idx := {}
	for p in cont_data.get("places", []):
		place_tile_idx[int(p.tile[1]) * width + int(p.tile[0])] = true

	var has_qi: bool = _grid.has_qi()
	var b_ls := [_grid.layer_info("BIO1"), _grid.layer_info("BIO2"), _grid.layer_info("BIO3")]
	var s_ls := [_grid.layer_info("SHR1"), _grid.layer_info("SHR2"), _grid.layer_info("SHR3")]
	var d_ls := [_grid.layer_info("DAN1"), _grid.layer_info("DAN2"), _grid.layer_info("DAN3")] if has_qi else []
	var main_l: Dictionary = _grid.layer_info("MAIN")
	var road_l: Dictionary = _grid.layer_info("ROAD")
	var feat_l: Dictionary = _grid.layer_info("FEAT")
	var elev_l: Dictionary = _grid.layer_info("ELEV")
	var regn_l: Dictionary = _grid.layer_info("REGN")
	var fast_u8: bool = int(main_l.bytes) == 1 and int(road_l.bytes) == 1
	for k in 3:
		fast_u8 = (
			fast_u8 and int(b_ls[k].bytes) == 1 and int(s_ls[k].bytes) == 1 and (not has_qi or int(d_ls[k].bytes) == 1)
		)

	var sea_id: int = ContinentGrid.SEA_ID
	var lake_id: int = ContinentGrid.LAKE_ID
	var road_lane: int = ContinentGrid.ROAD_LANE
	var road_road: int = ContinentGrid.ROAD_ROAD
	var road_trunk: int = ContinentGrid.ROAD_TRUNK

	if fast_u8:
		var bios: Array[PackedByteArray] = []
		var shrs: Array[PackedByteArray] = []
		var dans: Array[PackedByteArray] = []
		for k in 3:
			bios.append(b_ls[k].data)
			shrs.append(s_ls[k].data)
			if has_qi:
				dans.append(d_ls[k].data)
		var main_d: PackedByteArray = main_l.data
		var road_d: PackedByteArray = road_l.data
		var feat_d: PackedByteArray = feat_l.data
		var elev_d: PackedByteArray = elev_l.data
		var regn_d: PackedByteArray = regn_l.data
		var feat_u8: bool = int(feat_l.bytes) == 1
		var elev_u8: bool = int(elev_l.bytes) == 1
		var elev_signed: bool = bool(elev_l.signed)
		var regn_u8: bool = int(regn_l.bytes) == 1
		var regn_signed: bool = bool(regn_l.signed)
		var bcost_lut := PackedFloat64Array()
		bcost_lut.resize(256)
		var hz_lut := PackedFloat64Array()
		hz_lut.resize(256)
		var hz_max_idx: int = hz.size() - 1
		var hz0: float = float(hz[0])
		for idx_v in 256:
			bcost_lut[idx_v] = float(bcost.get(names.get(idx_v, ""), 1.5))
			hz_lut[idx_v] = float(hz[clampi(idx_v - 1, 0, hz_max_idx)])
		var reg_tiles := PackedInt32Array()
		reg_tiles.resize(256)
		var reg_sums := PackedFloat64Array()
		reg_sums.resize(256)
		var i: int = 0
		for y in height:
			for x in width:
				_elev[i] = (
					elev_d[i] if elev_u8 else (elev_d.decode_s16(i << 1) if elev_signed else elev_d.decode_u16(i << 1))
				)
				var w: float = 0.0
				var cost_tot: float = 0.0
				var dan_tot: float = 0.0
				var haz_tot: float = 0.0
				for k in 3:
					var bk: int = bios[k][i]
					var sk: int = shrs[k][i]
					if sk > 0 and bk != sea_id and bk != lake_id and bk != 255:
						var sf: float = float(sk)
						w += sf
						cost_tot += sf * bcost_lut[bk]
						if has_qi:
							var dk: int = dans[k][i]
							dan_tot += sf * float(dk)
							haz_tot += sf * hz_lut[dk]
				var c_wild: float = cost_tot / w if w > 0.0 else 0.0
				if not has_qi:
					_danger[i] = 1
					_hazard[i] = hz0
				elif w > 0.0:
					_danger[i] = clampi(int(floor(dan_tot / w + 0.5)), 1, 4)
					_hazard[i] = haz_tot / w
				else:
					var d0: int = dans[0][i]
					_danger[i] = clampi(d0, 1, 4)
					_hazard[i] = hz_lut[d0]
				var road: int = road_d[i]
				var main: int = main_d[i]
				var mode: int = MODE_WILD
				var c: float = c_wild
				if road == road_lane:
					mode = MODE_SEA
					c = 1.0
				elif road == road_road or road == road_trunk:
					mode = MODE_ROAD
					c = 1.0 + share_r * (c_wild - 1.0)
				else:
					var feat: int = feat_d[i] if feat_u8 else feat_d.decode_u16(i << 1)
					if (feat & RIVER_BIT) != 0 or main == lake_id:
						mode = MODE_RIVER
						c = 1.0
					elif main == sea_id or c_wild <= 0.0:
						mode = MODE_WILD if place_tile_idx.has(i) else MODE_NONE
						c = maxf(c_wild, 1.0) if mode == MODE_WILD else c_wild
				_mode[i] = mode
				_cost[i] = c
				if mode == MODE_WILD:
					var rid: int = (
						regn_d[i]
						if regn_u8
						else (regn_d.decode_s16(i << 1) if regn_signed else regn_d.decode_u16(i << 1))
					)
					if rid >= 0 and rid < 256:
						reg_tiles[rid] += 1
						reg_sums[rid] += c
					else:
						var st: Dictionary = _regions.get(rid, {"tiles": 0, "sum": 0.0})
						st["tiles"] = int(st["tiles"]) + 1
						st["sum"] = float(st["sum"]) + c
						_regions[rid] = st
				if mode == MODE_NONE:
					_ground.set_point_solid(Vector2i(x, y), true)
				else:
					_ground.set_point_weight_scale(Vector2i(x, y), c / sp_lut[mode] / _unit)
				i += 1
		for rid in 256:
			if reg_tiles[rid] > 0:
				_regions[rid] = {"tiles": reg_tiles[rid], "sum": reg_sums[rid]}
	else:
		for y in height:
			for x in width:
				var i: int = y * width + x
				_elev[i] = _grid.elevation_m(x, y)
				var stats: Array = _eval_tile_slow(x, y, hz, bcost, names, has_qi)
				_danger[i] = int(stats[0])
				_hazard[i] = float(stats[1])
				var c_wild: float = float(stats[2])
				var road: int = _grid.road(x, y)
				var main: int = _grid.main_biome(x, y)
				var mode: int = MODE_WILD
				var c: float = c_wild
				if road == road_lane:
					mode = MODE_SEA
					c = 1.0
				elif road == road_road or road == road_trunk:
					mode = MODE_ROAD
					c = 1.0 + share_r * (c_wild - 1.0)
				elif (_grid.features(x, y) & RIVER_BIT) != 0 or main == lake_id:
					mode = MODE_RIVER
					c = 1.0
				elif main == sea_id or c_wild <= 0.0:
					mode = MODE_WILD if place_tile_idx.has(i) else MODE_NONE
					c = maxf(c_wild, 1.0) if mode == MODE_WILD else c_wild
				_mode[i] = mode
				_cost[i] = c
				if mode == MODE_WILD:
					var rid: int = _grid.region(x, y)
					var st: Dictionary = _regions.get(rid, {"tiles": 0, "sum": 0.0})
					st.tiles += 1
					st.sum += c
					_regions[rid] = st
				if mode == MODE_NONE:
					_ground.set_point_solid(Vector2i(x, y), true)
				else:
					_ground.set_point_weight_scale(Vector2i(x, y), c / sp_lut[mode] / _unit)
	_air = _new_astar()
	_safe_ground = null
	_safe_ground_hz_w = -1.0
	var meta: Dictionary = WorldCacheBin.extract_tile_meta(_grid)
	_main_biome = meta["main_biome"]
	_regn_tile = meta["regn_tile"]
	if not disk_key.is_empty():
		WorldCacheBin.save_travel_grid(self, disk_key)


func _eval_tile_slow(x: int, y: int, hz: Array, bcost: Dictionary, names: Dictionary, has_qi: bool) -> Array:
	var w: float = 0.0
	var cost_tot: float = 0.0
	var dan_tot: float = 0.0
	var haz_tot: float = 0.0
	var hz_max: int = hz.size() - 1
	for k in 3:
		var b: int = _grid.value("BIO%d" % (k + 1), x, y)
		var s: float = float(_grid.value("SHR%d" % (k + 1), x, y))
		if s <= 0.0 or b == ContinentGrid.SEA_ID or b == ContinentGrid.LAKE_ID or b == 255:
			continue
		w += s
		cost_tot += s * float(bcost.get(names.get(b, ""), 1.5))
		if has_qi:
			var d: int = _grid.value("DAN%d" % (k + 1), x, y)
			dan_tot += s * float(d)
			haz_tot += s * float(hz[clampi(d - 1, 0, hz_max)])
	var c_wild: float = cost_tot / w if w > 0.0 else 0.0
	if not has_qi:
		return [1, float(hz[0]), c_wild]
	if w > 0.0:
		return [clampi(int(floor(dan_tot / w + 0.5)), 1, 4), haz_tot / w, c_wild]
	var d0: int = _grid.value("DAN1", x, y)
	return [clampi(d0, 1, 4), float(hz[clampi(d0 - 1, 0, hz_max)]), 0.0]


func _speed(mode: int, downstream: bool) -> float:
	var sp: Dictionary = _rules.speed
	match mode:
		MODE_ROAD:
			return float(sp.road)
		MODE_SEA:
			return float(sp.sea)
		MODE_RIVER:
			return float(sp.river_down) if downstream else float(sp.river_up)
		_:
			return float(sp.wilderness)


## A region's wilderness for Formula F's search: {tiles, mean_cost} (continent region id).
func region_stats(region_cid: int) -> Dictionary:
	var st: Dictionary = _regions.get(region_cid, {"tiles": 0, "sum": 0.0})
	return {
		"tiles": int(st.tiles), "mean_cost": float(st.sum) / maxf(1.0, float(st.tiles)) if int(st.tiles) > 0 else 1.5
	}


## The flight speed of realm [param realm_id] (tiles a season), 0 when that realm cannot fly.
func flight_speed(realm_id: String) -> float:
	return float(_rules.speed.flight.get(realm_id, 0.0))


## Whether a tile can be stood on (land, a road, a river or a lane).
func passable(t: Vector2i) -> bool:
	return _in(t) and _mode[t.y * width + t.x] != MODE_NONE


## Cached ground A* tile step count from [param a] to [param b], or `-1` when `a == b`,
## out of bounds, impassable, or unreachable (matches `trip(a, b).steps.size()` bit-identically).
func ground_step_distance(a: Vector2i, b: Vector2i) -> int:
	if not _in(a) or not _in(b) or a == b:
		return -1
	var idx_a: int = a.y * width + a.x
	var idx_b: int = b.y * width + b.x
	var ckey: Variant = ((idx_a << 30) | idx_b) if (width * height < (1 << 30)) else Vector4i(a.x, a.y, b.x, b.y)
	var hit: Variant = _ground_dist_cache.get(ckey, null)
	if hit != null:
		return int(hit)
	var steps: int = -1
	if _mode[idx_a] != MODE_NONE and _mode[idx_b] != MODE_NONE:
		var path: Array[Vector2i] = _ground.get_id_path(a, b)
		if path.size() >= 2:
			steps = path.size() - 1
	if _ground_dist_cache.size() >= _MAX_GROUND_DIST_CACHE:
		_ground_dist_cache.clear()
	_ground_dist_cache[ckey] = steps
	return steps


## The trip from tile [param a] to tile [param b] by [param how] ("ground" or "flight"), at speed factor [param f]
## (Formula D's max(f_min, 1 + tsp / 100)) and, for flight, the realm's [param fly_speed]: {tiles: [Vector2i],
## steps: [{tile, mode, dt, danger}], seasons, by_mode: {mode name: seasons}}; {} when there is no way.
func trip(a: Vector2i, b: Vector2i, how: String = "ground", f: float = 1.0, fly_speed: float = 0.0) -> Dictionary:
	if not _in(a) or not _in(b) or a == b:
		return {}
	var path: Array[Vector2i] = []
	if how == "flight":
		if fly_speed <= 0.0:
			return {}
		path = _air.get_id_path(a, b)
	else:
		if not passable(a) or not passable(b):
			return {}
		path = _ground.get_id_path(a, b)
	if path.size() < 2:
		return {}
	var steps: Array = []
	var by_mode := {}
	var total: float = 0.0
	for k in range(1, path.size()):
		var p: Vector2i = path[k - 1]
		var t: Vector2i = path[k]
		var i: int = t.y * width + t.x
		var step: float = 1.0 if (p.x == t.x or p.y == t.y) else sqrt(2.0)
		var mode: int = _mode[i]
		var dt: float = (
			step / (fly_speed * f)
			if how == "flight"
			else step * float(_cost[i]) / (_speed(mode, _elev[i] < _elev[p.y * width + p.x]) * f)
		)
		var name: String = MODE_NAMES[5] if how == "flight" else MODE_NAMES[mode]
		total += dt
		by_mode[name] = float(by_mode.get(name, 0.0)) + dt
		steps.append({"tile": t, "mode": name, "dt": dt, "danger": int(_danger[i]), "hazard": float(_hazard[i])})
	return {"tiles": path, "steps": steps, "seasons": total, "by_mode": by_mode}


func _safe_ground_astar(safe_hz_w: float) -> AStarGrid2D:
	if _safe_ground != null and is_equal_approx(_safe_ground_hz_w, safe_hz_w):
		return _safe_ground
	var a: AStarGrid2D = _new_astar()
	var sp: Dictionary = _rules.speed
	var sp_lut := PackedFloat64Array([1.0, float(sp.wilderness), float(sp.road), float(sp.river_up), float(sp.sea)])
	var mf: Dictionary = _rules.get("mode_factor", {})
	var mf_lut := PackedFloat64Array(
		[
			1.0,
			float(mf.get("wilderness", 1.0)),
			float(mf.get("road", 0.4)),
			float(mf.get("river", 0.3)),
			float(mf.get("sea", 0.5)),
		]
	)
	var unit: float = maxf(1e-9, _unit)
	var idx: int = 0
	for y in height:
		for x in width:
			var m: int = int(_mode[idx])
			if m == MODE_NONE:
				a.set_point_solid(Vector2i(x, y), true)
			else:
				var base_w: float = float(_cost[idx]) / sp_lut[m] / unit
				var hz_penalty: float = 1.0 + safe_hz_w * float(_hazard[idx]) * mf_lut[m]
				a.set_point_weight_scale(Vector2i(x, y), base_w * hz_penalty)
			idx += 1
	_safe_ground = a
	_safe_ground_hz_w = safe_hz_w
	return a


## Ground trip from tile [param a] to tile [param b] weighting each tile by hazard-avoidance posture
## (`1 + safe_hz_w * hazard * mode_factor`), at speed factor [param f]. Returns `{}` when impassable or unreachable.
func trip_safe_roads(a: Vector2i, b: Vector2i, f: float = 1.0, safe_hz_w: float = -1.0) -> Dictionary:
	if not passable(a) or not passable(b) or a == b:
		return {}
	var eff_w: float = (
		maxf(0.0, safe_hz_w)
		if safe_hz_w >= 0.0
		else maxf(0.0, float(_rules.get("safe_roads_hazard_weight", 6.0)))
	)
	var safe_a: AStarGrid2D = _safe_ground_astar(eff_w)
	var path: Array[Vector2i] = safe_a.get_id_path(a, b)
	if path.size() < 2:
		return {}
	var steps: Array = []
	var by_mode := {}
	var total: float = 0.0
	for k in range(1, path.size()):
		var p: Vector2i = path[k - 1]
		var t: Vector2i = path[k]
		var i: int = t.y * width + t.x
		var step: float = 1.0 if (p.x == t.x or p.y == t.y) else sqrt(2.0)
		var m: int = int(_mode[i])
		var dt: float = step * float(_cost[i]) / (_speed(m, _elev[i] < _elev[p.y * width + p.x]) * f)
		var m_name: String = MODE_NAMES[m]
		total += dt
		by_mode[m_name] = float(by_mode.get(m_name, 0.0)) + dt
		steps.append({"tile": t, "mode": m_name, "dt": dt, "danger": int(_danger[i]), "hazard": float(_hazard[i])})
	return {"tiles": path, "steps": steps, "seasons": total, "by_mode": by_mode, "safe_roads": true}


## Formula E for a trip: the stretches (one per season, by cumulative time) and each one's encounter chance
## 1 - exp(-sum h[d_t] * m_mode * dt_t). Returns [{season, chance, tile, mode, danger}] (tile and mode: where the
## stretch spent most of its time, for the encounter's setting).
func stretches(trip_rec: Dictionary) -> Array:
	var hz: Array = _rules.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var mf: Dictionary = _rules.get("mode_factor", {})
	var out: Array = []
	var acc: float = 0.0
	var cur := {"season": 0, "sum": 0.0, "weight": {}, "best": {}}
	for st in trip_rec.get("steps", []):
		var dt: float = float(st.dt)
		while dt > 0.0:
			var take: float = minf(dt, float(cur.season + 1) - acc)
			var h: float = (
				float(st.hazard) if st.has("hazard") else float(hz[clampi(int(st.danger) - 1, 0, hz.size() - 1)])
			)
			cur.sum += h * float(mf.get(str(st.mode), 1.0)) * take
			var key: String = "%s|%d" % [st.mode, int(st.danger)]
			cur.weight[key] = float(cur.weight.get(key, 0.0)) + take
			if float(cur.weight[key]) >= float(cur.best.get("w", -1.0)):
				cur.best = {"w": cur.weight[key], "tile": st.tile, "mode": st.mode, "danger": int(st.danger)}
			acc += take
			dt -= take
			if acc >= float(cur.season + 1) - 1e-9 and dt > 0.0:
				out.append(_close(cur))
				cur = {"season": int(cur.season) + 1, "sum": 0.0, "weight": {}, "best": {}}
	if not cur.best.is_empty():
		out.append(_close(cur))
	return out


static func _close(cur: Dictionary) -> Dictionary:
	return {
		"season": int(cur.season),
		"chance": 1.0 - exp(-float(cur.sum)),
		"tile": cur.best.tile,
		"mode": str(cur.best.mode),
		"danger": int(cur.best.danger)
	}


## The main biome id of a tile (for an encounter's setting).
func biome_at(t: Vector2i) -> int:
	if not _in(t):
		return -1
	return _main_biome[t.y * width + t.x] if not _main_biome.is_empty() else (_grid.main_biome(t.x, t.y) if _grid != null else -1)


## Returns the continent region id of tile [param t], or `-1` when no grid is loaded.
func region_at(t: Vector2i) -> int:
	if not _regn_tile.is_empty():
		return _regn_tile[t.y * width + t.x] if _in(t) else 0
	return _grid.region(t.x, t.y) if _grid != null else -1


func _in(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < height
