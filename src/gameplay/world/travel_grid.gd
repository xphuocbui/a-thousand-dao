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
var _cost: PackedFloat32Array     # c_t per tile (seasons per tile at base speed = c_t / v_mode)
var _danger: PackedByteArray
var _hazard: PackedFloat32Array   # Formula E: sum_p w_p h[d_p] / sum_p w_p over the tile's land parts
var _elev: PackedInt32Array
var _ground: AStarGrid2D
var _air: AStarGrid2D
var _unit: float = 1.0            # the cheapest seasons-per-tile: A* weights are dt / _unit, so they stay >= 1
var _regions: Dictionary = {}     # continent region id -> {tiles: wilderness tiles, mean_cost: their mean c_t}
var _ground_dist_cache: Dictionary = {}  # directed (idx_a << 30) | idx_b -> ground step count (-1 if no path)


static func _cache_key(gd: GameData) -> String:
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var rules: Dictionary = gd.file(RULES_FILE)
	var map_ver: String = str(cont.get("map_version", ""))
	var grid_file: String = str(cont.get("grid_file", ""))
	var qi_file: String = str(cont.get("qi_file", ""))
	var legend_sha: String = JSON.stringify(cont.get("legend", {}).get("biome_ids", {}), "", true, true).sha256_text()
	var rules_sha: String = JSON.stringify(rules, "", true, true).sha256_text()
	var raw_places: Array = cont.get("places", [])
	var place_coords := PackedInt32Array()
	place_coords.resize(raw_places.size() * 2)
	var pi: int = 0
	for p in raw_places:
		var t: Array = p.tile
		place_coords[pi] = int(t[0])
		place_coords[pi + 1] = int(t[1])
		pi += 2
	return "%s|%s|%s|%s|%d|%s" % [map_ver, grid_file, qi_file, legend_sha, hash(place_coords), rules_sha]


## The travel grid of [param gd]'s continent, built once and cached by content key (map/grid/travel rules);
## null when the continent has no grid.
static func of(gd: GameData) -> TravelGrid:
	var key: String = _cache_key(gd)
	if _cache.has(key):
		return _cache[key]
	var tg := TravelGrid.new()
	tg.build(gd)
	if _cache_order.size() >= _MAX_CACHE_ENTRIES:
		var oldest: String = _cache_order.pop_front()
		_cache.erase(oldest)
	_cache[key] = tg
	_cache_order.append(key)
	return tg


## Returns the minimum ground seasons-per-tile unit used to normalize A* edge weights.
func min_tile_unit() -> float:
	return _unit


## Populates this travel grid's terrain modes, tile costs, hazards, and A* graphs from [param gd].
func build(gd: GameData) -> void:
	_rules = gd.file(RULES_FILE).duplicate(true)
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
	var hz: Array = _rules.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	_elev.resize(n)
	var bcost: Dictionary = _rules.biome_cost
	var names: Dictionary = {}
	var cont_data: Dictionary = gd.file(ContinentData.DATA_FILE)
	var legend: Dictionary = cont_data.get("legend", {}).get("biome_ids", {})
	for k in legend:
		names[int(k)] = str(legend[k]).to_lower().replace(" ", "_")
	var share_r: float = float(_rules.road_terrain_share)
	var sp: Dictionary = _rules.speed
	var sp_wild: float = float(sp.wilderness)
	var sp_road: float = float(sp.road)
	var sp_river_up: float = float(sp.river_up)
	var sp_sea: float = float(sp.sea)
	_unit = 1.0 / maxf(sp_sea, float(sp.river_down))
	_ground = AStarGrid2D.new()
	_ground.region = Rect2i(0, 0, width, height)
	_ground.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS   # as the exported routes step (export_continent.py N8)
	_ground.update()
	var place_tile_idx := {}
	for p in cont_data.get("places", []):
		place_tile_idx[int(p.tile[1]) * width + int(p.tile[0])] = true

	var has_qi: bool = _grid.has_qi()
	var bio1_l: Dictionary = _grid.layer_info("BIO1")
	var bio2_l: Dictionary = _grid.layer_info("BIO2")
	var bio3_l: Dictionary = _grid.layer_info("BIO3")
	var shr1_l: Dictionary = _grid.layer_info("SHR1")
	var shr2_l: Dictionary = _grid.layer_info("SHR2")
	var shr3_l: Dictionary = _grid.layer_info("SHR3")
	var main_l: Dictionary = _grid.layer_info("MAIN")
	var road_l: Dictionary = _grid.layer_info("ROAD")
	var feat_l: Dictionary = _grid.layer_info("FEAT")
	var elev_l: Dictionary = _grid.layer_info("ELEV")
	var regn_l: Dictionary = _grid.layer_info("REGN")
	var dan1_l: Dictionary = _grid.layer_info("DAN1") if has_qi else {}
	var dan2_l: Dictionary = _grid.layer_info("DAN2") if has_qi else {}
	var dan3_l: Dictionary = _grid.layer_info("DAN3") if has_qi else {}
	var fast_u8: bool = (
		int(bio1_l.bytes) == 1 and int(bio2_l.bytes) == 1 and int(bio3_l.bytes) == 1
		and int(shr1_l.bytes) == 1 and int(shr2_l.bytes) == 1 and int(shr3_l.bytes) == 1
		and int(main_l.bytes) == 1 and int(road_l.bytes) == 1
		and (not has_qi or (int(dan1_l.bytes) == 1 and int(dan2_l.bytes) == 1 and int(dan3_l.bytes) == 1))
	)

	if fast_u8:
		var bio1_d: PackedByteArray = bio1_l.data
		var bio2_d: PackedByteArray = bio2_l.data
		var bio3_d: PackedByteArray = bio3_l.data
		var shr1_d: PackedByteArray = shr1_l.data
		var shr2_d: PackedByteArray = shr2_l.data
		var shr3_d: PackedByteArray = shr3_l.data
		var main_d: PackedByteArray = main_l.data
		var road_d: PackedByteArray = road_l.data
		var feat_d: PackedByteArray = feat_l.data
		var feat_u8: bool = int(feat_l.bytes) == 1
		var elev_d: PackedByteArray = elev_l.data
		var elev_u8: bool = int(elev_l.bytes) == 1
		var elev_signed: bool = bool(elev_l.signed)
		var regn_d: PackedByteArray = regn_l.data
		var regn_u8: bool = int(regn_l.bytes) == 1
		var regn_signed: bool = bool(regn_l.signed)
		var dan1_d: PackedByteArray = dan1_l.data if has_qi else PackedByteArray()
		var dan2_d: PackedByteArray = dan2_l.data if has_qi else PackedByteArray()
		var dan3_d: PackedByteArray = dan3_l.data if has_qi else PackedByteArray()

		var biome_cost_lut := PackedFloat64Array()
		biome_cost_lut.resize(256)
		for b_id in range(256):
			biome_cost_lut[b_id] = float(bcost.get(names.get(b_id, ""), 1.5))

		var hz_max_idx: int = hz.size() - 1
		var hz0: float = float(hz[0])
		var hz_lut := PackedFloat64Array()
		hz_lut.resize(256)
		for d_val in range(256):
			hz_lut[d_val] = float(hz[clampi(d_val - 1, 0, hz_max_idx)])

		var reg_tiles := PackedInt32Array()
		var reg_sums := PackedFloat64Array()
		reg_tiles.resize(256)
		reg_sums.resize(256)

		var sea_id: int = ContinentGrid.SEA_ID
		var lake_id: int = ContinentGrid.LAKE_ID
		var road_lane: int = ContinentGrid.ROAD_LANE
		var road_road: int = ContinentGrid.ROAD_ROAD
		var road_trunk: int = ContinentGrid.ROAD_TRUNK
		var i: int = 0
		for y in height:
			for x in width:
				if elev_u8:
					_elev[i] = elev_d[i]
				elif elev_signed:
					_elev[i] = elev_d.decode_s16(i << 1)
				else:
					_elev[i] = elev_d.decode_u16(i << 1)

				var w: float = 0.0
				var cost_tot: float = 0.0
				var dan_tot: float = 0.0
				var haz_tot: float = 0.0

				var b1: int = bio1_d[i]
				var s1: int = shr1_d[i]
				if s1 > 0 and b1 != sea_id and b1 != lake_id and b1 != 255:
					var sf1: float = float(s1)
					w += sf1
					cost_tot += sf1 * biome_cost_lut[b1]
					if has_qi:
						var d1: int = dan1_d[i]
						dan_tot += sf1 * float(d1)
						haz_tot += sf1 * hz_lut[d1]

				var b2: int = bio2_d[i]
				var s2: int = shr2_d[i]
				if s2 > 0 and b2 != sea_id and b2 != lake_id and b2 != 255:
					var sf2: float = float(s2)
					w += sf2
					cost_tot += sf2 * biome_cost_lut[b2]
					if has_qi:
						var d2: int = dan2_d[i]
						dan_tot += sf2 * float(d2)
						haz_tot += sf2 * hz_lut[d2]

				var b3: int = bio3_d[i]
				var s3: int = shr3_d[i]
				if s3 > 0 and b3 != sea_id and b3 != lake_id and b3 != 255:
					var sf3: float = float(s3)
					w += sf3
					cost_tot += sf3 * biome_cost_lut[b3]
					if has_qi:
						var d3: int = dan3_d[i]
						dan_tot += sf3 * float(d3)
						haz_tot += sf3 * hz_lut[d3]

				var c_wild: float
				if w > 0.0:
					c_wild = cost_tot / w
					if has_qi:
						_danger[i] = clampi(int(floor(dan_tot / w + 0.5)), 1, 4)
						_hazard[i] = haz_tot / w
					else:
						_danger[i] = 1
						_hazard[i] = hz0
				else:
					c_wild = 0.0
					if has_qi:
						var d0: int = dan1_d[i]
						_danger[i] = clampi(d0, 1, 4)
						_hazard[i] = hz_lut[d0]
					else:
						_danger[i] = 1
						_hazard[i] = hz0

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
						mode = MODE_RIVER   # boats on rivers and lakes (rule 9), so a lake place can be rowed to
						c = 1.0
					elif main == sea_id or c_wild <= 0.0:
						mode = MODE_NONE
						if place_tile_idx.has(i):   # a lake or island place: its own tile can be stood on
							mode = MODE_WILD
							c = maxf(c_wild, 1.0)
				_mode[i] = mode
				_cost[i] = c
				if mode == MODE_WILD:
					var rid: int = regn_d[i] if regn_u8 else (regn_d.decode_s16(i << 1) if regn_signed else regn_d.decode_u16(i << 1))
					if rid >= 0 and rid < 256:
						reg_tiles[rid] += 1
						reg_sums[rid] += c
					elif _regions.has(rid):
						var st: Dictionary = _regions[rid]
						st["tiles"] = int(st["tiles"]) + 1
						st["sum"] = float(st["sum"]) + c
					else:
						_regions[rid] = {"tiles": 1, "sum": c}
				if mode == MODE_NONE:
					_ground.set_point_solid(Vector2i(x, y), true)
				else:
					# plan rivers at the slower upstream speed; the trip's time is worked out exactly afterwards
					var spd: float = sp_wild
					if mode == MODE_ROAD:
						spd = sp_road
					elif mode == MODE_RIVER:
						spd = sp_river_up
					elif mode == MODE_SEA:
						spd = sp_sea
					_ground.set_point_weight_scale(Vector2i(x, y), c / spd / _unit)
				i += 1

		for rid in range(256):
			var cnt: int = reg_tiles[rid]
			if cnt > 0:
				_regions[rid] = {"tiles": cnt, "sum": reg_sums[rid]}
	else:
		for y in height:
			for x in width:
				var i: int = y * width + x
				_elev[i] = _grid.elevation_m(x, y)
				_danger[i] = _tile_danger(x, y)
				_hazard[i] = _tile_hazard(x, y, hz)
				var road: int = _grid.road(x, y)
				var main: int = _grid.main_biome(x, y)
				var c_wild: float = _wild_cost(x, y, bcost, names)
				var mode: int = MODE_WILD
				var c: float = c_wild
				if road == ContinentGrid.ROAD_LANE:
					mode = MODE_SEA
					c = 1.0
				elif road == ContinentGrid.ROAD_ROAD or road == ContinentGrid.ROAD_TRUNK:
					mode = MODE_ROAD
					c = 1.0 + share_r * (c_wild - 1.0)
				elif _grid.features(x, y) & RIVER_BIT or main == ContinentGrid.LAKE_ID:
					mode = MODE_RIVER   # boats on rivers and lakes (rule 9), so a lake place can be rowed to
					c = 1.0
				elif main == ContinentGrid.SEA_ID or c_wild <= 0.0:
					mode = MODE_NONE
					if place_tile_idx.has(i):   # a lake or island place: its own tile can be stood on
						mode = MODE_WILD
						c = maxf(c_wild, 1.0)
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
					# plan rivers at the slower upstream speed; the trip's time is worked out exactly afterwards
					_ground.set_point_weight_scale(Vector2i(x, y), c / _speed(mode, false) / _unit)
	_air = AStarGrid2D.new()
	_air.region = Rect2i(0, 0, width, height)
	_air.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	_air.update()


## The tile's danger over its land parts by share (Formula C tile_values), 1-4; the largest part for a water tile.
func _tile_danger(x: int, y: int) -> int:
	if not _grid.has_qi():
		return 1
	var tot: float = 0.0
	var w: float = 0.0
	for k in 3:
		var b: int = _grid.value("BIO%d" % (k + 1), x, y)
		var s: float = float(_grid.value("SHR%d" % (k + 1), x, y))
		if s <= 0.0 or b == ContinentGrid.SEA_ID or b == ContinentGrid.LAKE_ID or b == 255:
			continue
		tot += s * float(_grid.value("DAN%d" % (k + 1), x, y))
		w += s
	if w <= 0.0:
		return clampi(_grid.value("DAN1", x, y), 1, 4)
	return clampi(int(floor(tot / w + 0.5)), 1, 4)


## Formula E's hazard of a tile: its land parts' h[d_p] weighted by share (AC-TM-149: parts at danger 1 and 3, 60/40,
## give 0.37), the largest part's for a water tile.
func _tile_hazard(x: int, y: int, hz: Array) -> float:
	if not _grid.has_qi():
		return float(hz[0])
	var tot: float = 0.0
	var w: float = 0.0
	for k in 3:
		var b: int = _grid.value("BIO%d" % (k + 1), x, y)
		var s: float = float(_grid.value("SHR%d" % (k + 1), x, y))
		if s <= 0.0 or b == ContinentGrid.SEA_ID or b == ContinentGrid.LAKE_ID or b == 255:
			continue
		tot += s * float(hz[clampi(_grid.value("DAN%d" % (k + 1), x, y) - 1, 0, hz.size() - 1)])
		w += s
	if w <= 0.0:
		return float(hz[clampi(_grid.value("DAN1", x, y) - 1, 0, hz.size() - 1)])
	return tot / w


## c_wild of a tile: its land parts' biome costs weighted by share; 0 when it has no land part.
func _wild_cost(x: int, y: int, bcost: Dictionary, names: Dictionary) -> float:
	var tot: float = 0.0
	var w: float = 0.0
	for k in 3:
		var b: int = _grid.value("BIO%d" % (k + 1), x, y)
		var s: float = float(_grid.value("SHR%d" % (k + 1), x, y))
		if s <= 0.0 or b == ContinentGrid.SEA_ID or b == ContinentGrid.LAKE_ID or b == 255:
			continue
		tot += s * float(bcost.get(names.get(b, ""), 1.5))
		w += s
	return tot / w if w > 0.0 else 0.0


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
	return {"tiles": int(st.tiles), "mean_cost": float(st.sum) / maxf(1.0, float(st.tiles)) if int(st.tiles) > 0 else 1.5}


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
		var dt: float
		var name: String
		if how == "flight":
			dt = step / (fly_speed * f)
			name = MODE_NAMES[5]
		else:
			var down: bool = _elev[i] < _elev[p.y * width + p.x]
			dt = step * float(_cost[i]) / (_speed(mode, down) * f)
			name = MODE_NAMES[mode]
		total += dt
		by_mode[name] = float(by_mode.get(name, 0.0)) + dt
		steps.append({"tile": t, "mode": name, "dt": dt, "danger": int(_danger[i]), "hazard": float(_hazard[i])})
	return {"tiles": path, "steps": steps, "seasons": total, "by_mode": by_mode}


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
			var room: float = float(cur.season + 1) - acc
			var take: float = minf(dt, room)
			var h: float = float(st.hazard) if st.has("hazard") else float(hz[clampi(int(st.danger) - 1, 0, hz.size() - 1)])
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
	return {"season": int(cur.season), "chance": 1.0 - exp(-float(cur.sum)), "tile": cur.best.tile,
		"mode": str(cur.best.mode), "danger": int(cur.best.danger)}


## The main biome id of a tile (for an encounter's setting).
func biome_at(t: Vector2i) -> int:
	return _grid.main_biome(t.x, t.y) if _in(t) else -1


## Returns the continent region id of tile [param t], or `-1` when no grid is loaded.
func region_at(t: Vector2i) -> int:
	return _grid.region(t.x, t.y) if _grid != null else -1


func _in(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < height
