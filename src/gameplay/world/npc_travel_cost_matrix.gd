class_name NpcTravelCostMatrix
extends RefCounted
## Compact (~3.3 MiB) transient hybrid travel-cost routing table across all named continent places
## (EPIC-NA-01 Story 3.0; ADR-0017 Decision 5.3; design/gdd/npc-agency-and-arcs.md #51 Formula C;
## design/gdd/travel-map.md Formula D).
##
## Replaces dense `N^2 x 5` travel matrices with a read-only hybrid structure:
## - `mode_band == 0` (Foot/Road/Sea-Lane, Luyen Khi / `realm_index == 0`):
##   Precomputes an `H x H` (`654 x 654`) on-network hub `PackedFloat32Array` (~1.63 MiB) of
##   shortest-path sums of per-edge `ContinentData.trip_seasons(route, travel)` (`v_sea = 90` on
##   `"lane"` sea routes, `v_road = 54` on `"trunk"`/`"road"`/`"track"`), an `H x H`
##   `PackedInt32Array` next-hop table (~1.63 MiB), and compact feeder-hub pairs (`< 32 KiB`) for
##   the ~840 off-network places priced at Euclidean tile distance divided by `v_wild = 18`.
## - `mode_band in 1..4` (Flight, Truc Co..Hoa Than / `realm_index 1..4`):
##   Zero matrix RAM (`0 B`); computes O(1) Euclidean tile distance divided by `v_fly[mode_band]`
##   directly from `place_pos_x` / `place_pos_y` and samples waypoints along the flight line on demand.
##
## Static cache is keyed on `world_continent.json.map_version` plus a SHA-256 hash of
## `travel_rules.json` so repeated lookups return the exact cached instance in `< 1 ms`.

## DataRegistry stem for the authored continent definition.
const CONTINENT_FILE := "world_continent"
## DataRegistry stem for travel speeds and floor parameters.
const TRAVEL_RULES_FILE := "travel_rules"
## Sentinel float cost returned for unknown, unreachable, or disqualified (> max_seasons) pairs.
const UNREACHABLE := -1.0
## Sentinel integer ETA returned for unknown, unreachable, or disqualified (> max_seasons) pairs.
const UNREACHABLE_SEASONS := -1
## Default maximum permissible NPC trip length in seasons (#51 Formula C `max_npc_travel_seasons`).
const DEFAULT_MAX_TRAVEL_SEASONS := 12.0
## Integer counterpart to [constant DEFAULT_MAX_TRAVEL_SEASONS].
const DEFAULT_MAX_TRAVEL_SEASONS_INT := 12
## Fallback minimum travel speed multiplier when absent from `travel_rules.json`.
const DEFAULT_TRAVEL_SPEED_FLOOR := 0.25
## Canonical flight-realm key order corresponding to `mode_band 1..4`.
const FLIGHT_REALM_KEYS := ["truc_co", "ket_dan", "nguyen_anh", "hoa_than"]
## Fallback speeds matching `assets/data/travel_rules.json` when synthetic test dicts omit keys.
const DEFAULT_ROAD_SPEED := 54.0
const DEFAULT_SEA_SPEED := 90.0
const DEFAULT_WILD_SPEED := 18.0
const DEFAULT_FLIGHT_SPEEDS := [0.0, 135.0, 200.0, 290.0, 400.0]

const _INF_COST := 1.0e20
const _EPS := 1.0e-6
const _MAX_CACHE_ENTRIES := 8

static var _cache_mutex: Mutex = Mutex.new()
static var _cache: Dictionary = {}
static var _cache_order: Array[String] = []
static var _gd_key_cache: Dictionary = {}

## Sorted continent integer place IDs indexed by compact `0..N-1` place index.
var place_continent_ids := PackedInt32Array()
## WorldDB string place IDs indexed by compact `0..N-1` place index (e.g. `"l1"`..`"l1494"`).
var place_ids := PackedStringArray()
## Place tile X coordinates indexed by compact `0..N-1` place index.
var place_pos_x := PackedFloat32Array()
## Place tile Y coordinates indexed by compact `0..N-1` place index.
var place_pos_y := PackedFloat32Array()
## Byte flag (`1` = on-network hub, `0` = off-network feeder) indexed by `0..N-1`.
var is_hub := PackedByteArray()
## Compact place index -> hub index `0..H-1`, or `-1` if off-network.
var place_to_hub := PackedInt32Array()
## Hub index `0..H-1` -> compact place index `0..N-1`.
var hub_to_place := PackedInt32Array()
## Compact place index -> hub index (`place_to_hub[i]` for hubs; nearest hub for feeders; `-1` if isolated).
var feeder_hub_idx := PackedInt32Array()
## Compact place index -> wilderness feeder cost in seasons (`0.0` for hubs; `-1.0` if isolated).
var feeder_cost := PackedFloat32Array()
## Flat `H x H` shortest-path cost matrix in seasons (`mode_band == 0`; `-1.0` if unreachable).
var hub_cost_matrix := PackedFloat32Array()
## Flat `H x H` shortest-path next-hop hub index (`mode_band == 0`; `-1` if unreachable).
var hub_next_hop := PackedInt32Array()

var _place_id_to_idx: Dictionary = {}
var _continent_id_to_idx: Dictionary = {}
var _place_count: int = 0
var _hub_count: int = 0
var _feeder_count: int = 0
var _flight_speeds := PackedFloat32Array()
var _road_speed: float = DEFAULT_ROAD_SPEED
var _sea_speed: float = DEFAULT_SEA_SPEED
var _wild_speed: float = DEFAULT_WILD_SPEED
var _travel_speed_floor: float = DEFAULT_TRAVEL_SPEED_FLOOR
var _build_ms: float = 0.0
var _cache_key: String = ""
## X-sorted spatial index over places for fast corridor AABB flight waypoint queries (100% parity).
var _x_sorted_pos_x := PackedFloat32Array()
var _x_sorted_pos_y := PackedFloat32Array()
var _x_sorted_idx := PackedInt32Array()
## Bounded per-instance memo cache of compact flight waypoint place-index chains: `(o_idx << 32) | (d_idx & 0xFFFFFFFF) -> PackedInt32Array`.
var _flight_wp_cache: Dictionary = {}
var _flight_wp_mutex: Mutex = Mutex.new()
const _MAX_FLIGHT_WP_CACHE := 4096
## Reusable single-walk scratch buffer for ground `step_place_id()` (zero per-call allocations).
var _ground_hop_scratch := PackedInt32Array()
## O(1) verified-crosswalk guard `(db_instance_id -> [WeakRef, places_count])` for full worlds.
var _verified_db_refs: Dictionary = {}
## True once this matrix's packed routing arrays are registered in `WorldSimCore`'s native cache.
var _native_registered: bool = false


## Returns the cached [NpcTravelCostMatrix] for [param gd] (and optional [param db] crosswalk),
## building and caching it on first access. Cache key combines `world_continent.json.map_version`
## with the SHA-256 hash of `travel_rules.json`.
static func get_or_build(gd: GameData, db: WorldDB = null) -> NpcTravelCostMatrix:
	if gd == null:
		return build_from_dicts({}, {}, db)
	var cont: Dictionary = gd.file(CONTINENT_FILE)
	var travel: Dictionary = gd.file(TRAVEL_RULES_FILE)
	var gd_id: int = gd.get_instance_id()
	var key: String = ""
	var cached: NpcTravelCostMatrix = null
	if _cache_mutex != null:
		_cache_mutex.lock()
	var gk_v: Variant = _gd_key_cache.get(gd_id, null)
	if gk_v is Array:
		var gka: Array = gk_v as Array
		if is_same((gka[0] as WeakRef).get_ref(), gd) and is_same(gka[1], cont) and is_same(gka[2], travel):
			key = str(gka[3])
	if key != "" and _cache.has(key):
		cached = _cache[key]
	if _cache_mutex != null:
		_cache_mutex.unlock()
	if cached != null:
		if db == null or cached._matches_db_crosswalk(db):
			return cached
		return cached._clone_with_db_crosswalk(db)
	if key == "":
		key = _compute_cache_key_from_dicts(cont, travel)
		if _cache_mutex != null:
			_cache_mutex.lock()
		if _gd_key_cache.size() >= 16:
			_gd_key_cache.clear()
		_gd_key_cache[gd_id] = [weakref(gd), cont, travel, key]
		if _cache.has(key):
			cached = _cache[key]
		if _cache_mutex != null:
			_cache_mutex.unlock()
		if cached != null:
			if db == null or cached._matches_db_crosswalk(db):
				return cached
			return cached._clone_with_db_crosswalk(db)
	var built: NpcTravelCostMatrix = _build_canonical(cont, travel, key)
	if _cache_mutex != null:
		_cache_mutex.lock()
	if _cache.has(key):
		# Another thread raced and populated the exact same key; keep the cached canonical instance.
		built = _cache[key]
	else:
		if _cache_order.size() >= _MAX_CACHE_ENTRIES:
			var evicted: String = _cache_order.pop_front()
			_cache.erase(evicted)
		_cache[key] = built
		_cache_order.append(key)
	if _cache_mutex != null:
		_cache_mutex.unlock()
	if db == null or built._matches_db_crosswalk(db):
		return built
	return built._clone_with_db_crosswalk(db)


## Builds a fresh, uncached [NpcTravelCostMatrix] directly from raw continent and travel rule
## dictionaries (primarily for deterministic unit testing with synthetic topologies).
static func build_from_dicts(
	continent_dict: Dictionary, travel_rules: Dictionary, db: WorldDB = null
) -> NpcTravelCostMatrix:
	var key: String = _compute_cache_key_from_dicts(continent_dict, travel_rules)
	var built: NpcTravelCostMatrix = _build_canonical(continent_dict, travel_rules, key)
	if db == null or built._matches_db_crosswalk(db):
		return built
	return built._clone_with_db_crosswalk(db)


## Clears the static matrix cache (for test teardown / cache-miss benchmarking).
static func clear_cache() -> void:
	if _cache_mutex != null:
		_cache_mutex.lock()
	_cache.clear()
	_cache_order.clear()
	_gd_key_cache.clear()
	if _cache_mutex != null:
		_cache_mutex.unlock()


## Computes the deterministic cache key from [param gd]'s `world_continent` `map_version` and
## `travel_rules` SHA-256 content hash.
static func compute_cache_key(gd: GameData) -> String:
	if gd == null:
		return ""
	return _compute_cache_key_from_dicts(gd.file(CONTINENT_FILE), gd.file(TRAVEL_RULES_FILE))


## Maps a cultivator's [param realm_index] (`0..4`) to its travel mode band (`0` = foot/road/sea,
## `1..4` = flight bands for Truc Co..Hoa Than).
static func mode_band_for_realm(realm_index: int) -> int:
	return clampi(realm_index, 0, 4)


## Returns exact travel cost in seasons from [param origin_id] to [param dest_id] for
## [param realm_index], or [constant UNREACHABLE] (`-1.0`) if either place is unknown,
## unreachable, or exceeds [param max_seasons] (never clamps/teleports).
## Check order: (1) unknown/unreachable -> `-1.0`, (2) same place -> `0.0`,
## (3) mode-band lookup & `> max_seasons` disqualification.
func cost_seasons(
	origin_id: String,
	dest_id: String,
	realm_index: int,
	max_seasons: float = DEFAULT_MAX_TRAVEL_SEASONS
) -> float:
	var o_idx: int = int(_place_id_to_idx.get(origin_id, -1))
	var d_idx: int = int(_place_id_to_idx.get(dest_id, -1))
	if o_idx < 0 or d_idx < 0:
		return UNREACHABLE
	if o_idx == d_idx:
		return 0.0
	var base_cost: float = _raw_cost_by_idx(o_idx, d_idx, realm_index)
	if base_cost < 0.0:
		return UNREACHABLE
	if max_seasons < 0.0:
		return UNREACHABLE if base_cost > 0.0 else 0.0
	if not is_inf(max_seasons) and base_cost > max_seasons + _EPS:
		return UNREACHABLE
	return base_cost


## Returns integer travel ETA in seasons (`#51` Formula C) for [param origin_id] -> [param dest_id]
## at [param realm_index] with optional speed multiplier [param travel_mult] (floored at
## `travel_rules.travel_speed_floor = 0.25`).
## Returns `0` for same-place/zero-cost trips, `1..max_seasons` for valid trips, or
## [constant UNREACHABLE_SEASONS] (`-1`) if unknown, unreachable, or `> max_seasons`.
func eta_seasons(
	origin_id: String,
	dest_id: String,
	realm_index: int,
	max_seasons: int = DEFAULT_MAX_TRAVEL_SEASONS_INT,
	travel_mult: float = 1.0
) -> int:
	var o_idx: int = int(_place_id_to_idx.get(origin_id, -1))
	var d_idx: int = int(_place_id_to_idx.get(dest_id, -1))
	if o_idx < 0 or d_idx < 0:
		return UNREACHABLE_SEASONS
	if o_idx == d_idx:
		return 0
	var base_cost: float = _raw_cost_by_idx(o_idx, d_idx, realm_index)
	if base_cost < 0.0:
		return UNREACHABLE_SEASONS
	if base_cost <= 0.0:
		return 0
	var mult: float = maxf(_travel_speed_floor, travel_mult)
	var scaled: float = base_cost / mult
	var raw_seasons: int = maxi(1, int(ceil(scaled - _EPS)))
	if raw_seasons > max_seasons:
		return UNREACHABLE_SEASONS
	return raw_seasons


## Reconstructs ordered WorldDB place-ID waypoints `[origin_id, ..., dest_id]` strictly on demand
## for departing travelers. Returns an empty `PackedStringArray` if unknown, unreachable, or
## exceeding [param max_seasons]; returns `[origin_id]` when `origin_id == dest_id` (known).
func build_waypoints(
	origin_id: String,
	dest_id: String,
	realm_index: int,
	max_seasons: float = DEFAULT_MAX_TRAVEL_SEASONS
) -> PackedStringArray:
	var o_idx: int = int(_place_id_to_idx.get(origin_id, -1))
	var d_idx: int = int(_place_id_to_idx.get(dest_id, -1))
	if o_idx < 0 or d_idx < 0:
		return PackedStringArray()
	if o_idx == d_idx:
		return PackedStringArray([place_ids[o_idx]])
	var c: float = cost_seasons(origin_id, dest_id, realm_index, max_seasons)
	if c < 0.0:
		return PackedStringArray()
	var band: int = mode_band_for_realm(realm_index)
	if band == 0:
		return _build_ground_waypoints(o_idx, d_idx)
	return _build_flight_waypoints(o_idx, d_idx)


## Returns the exact intermediate waypoint place ID at progress `elapsed_seasons / total_seasons`
## along `origin_id -> dest_id` for [param realm_index] without allocating a `PackedStringArray`
## of all intermediate strings. 100% identical to
## `build_waypoints(origin_id, dest_id, realm_index, INF)[wp_idx]` where
## `wp_idx = clampi(int(floor(float(path.size()) * float(elapsed_seasons) / float(maxi(1, total_seasons)))), 0, path.size() - 1)`.
## Returns `""` if either place is unknown or unreachable.
func step_place_id(
	origin_id: String,
	dest_id: String,
	realm_index: int,
	elapsed_seasons: int,
	total_seasons: int
) -> String:
	var o_idx: int = int(_place_id_to_idx.get(origin_id, -1))
	var d_idx: int = int(_place_id_to_idx.get(dest_id, -1))
	if o_idx < 0 or d_idx < 0:
		return ""
	if o_idx == d_idx:
		return place_ids[o_idx]
	var band: int = mode_band_for_realm(realm_index)
	var frac: float = float(elapsed_seasons) / float(maxi(1, total_seasons))
	if band == 0:
		var h_o: int = feeder_hub_idx[o_idx]
		var h_d: int = feeder_hub_idx[d_idx]
		if h_o < 0 or h_d < 0 or feeder_cost[o_idx] < 0.0 or feeder_cost[d_idx] < 0.0:
			return ""
		var h_cnt: int = _hub_count
		if hub_cost_matrix[h_o * h_cnt + h_d] < 0.0:
			return ""
		var cur: int = h_o
		var steps: int = 0
		if _ground_hop_scratch.size() < h_cnt:
			_ground_hop_scratch.resize(h_cnt)
		var hop_buf: PackedInt32Array = _ground_hop_scratch
		hop_buf[0] = cur
		while cur != h_d and steps < h_cnt:
			var nxt: int = hub_next_hop[cur * h_cnt + h_d]
			if nxt < 0:
				return ""
			cur = nxt
			steps += 1
			if steps < h_cnt:
				hop_buf[steps] = cur
		if cur != h_d:
			return ""
		var has_o_feeder: int = 1 if is_hub[o_idx] == 0 else 0
		var has_d_feeder: int = 1 if is_hub[d_idx] == 0 else 0
		var path_len: int = has_o_feeder + (steps + 1) + has_d_feeder
		var wp_idx: int = clampi(int(floor(float(path_len) * frac)), 0, path_len - 1)
		if has_o_feeder == 1 and wp_idx == 0:
			return place_ids[o_idx]
		if has_d_feeder == 1 and wp_idx == path_len - 1:
			return place_ids[d_idx]
		return place_ids[hub_to_place[hop_buf[wp_idx - has_o_feeder]]]

	if _flight_speeds[band] <= 0.0:
		return ""
	var wps_idx: PackedInt32Array = _flight_waypoint_indices(o_idx, d_idx)
	if wps_idx.is_empty():
		return ""
	var f_wp_idx: int = clampi(int(floor(float(wps_idx.size()) * frac)), 0, wps_idx.size() - 1)
	return place_ids[wps_idx[f_wp_idx]]


## Returns true if [param place_id] exists in this matrix's crosswalk.
func has_place(place_id: String) -> bool:
	return _place_id_to_idx.has(place_id)


## Returns the compact `0..N-1` index for [param place_id], or `-1` if unknown.
func place_index(place_id: String) -> int:
	return int(_place_id_to_idx.get(place_id, -1))


## Crosswalk lookup: continent integer place ID -> WorldDB string place ID (`""` if unknown).
func place_id_for_continent_id(continent_id: int) -> String:
	var idx: int = int(_continent_id_to_idx.get(continent_id, -1))
	return place_ids[idx] if idx >= 0 else ""


## Crosswalk lookup: WorldDB string place ID -> continent integer place ID (`-1` if unknown).
func continent_id_for_place_id(place_id: String) -> int:
	var idx: int = int(_place_id_to_idx.get(place_id, -1))
	return place_continent_ids[idx] if idx >= 0 else -1


## Returns the flight speed (tiles/season) for [param realm_index] (`0.0` for `mode_band == 0`).
func flight_speed_for_realm(realm_index: int) -> float:
	var band: int = mode_band_for_realm(realm_index)
	if band <= 0 or band >= _flight_speeds.size():
		return 0.0
	return _flight_speeds[band]


## Returns the total packed-array memory footprint in bytes (transient hybrid storage).
func memory_bytes() -> int:
	return _matrix_bytes() + _feeder_bytes() + _metadata_packed_bytes()


## Returns the wall-clock build time in milliseconds for the initial construction of this matrix.
func build_time_ms() -> float:
	return _build_ms


## Returns the deterministic cache key identifying this matrix's topology and travel rules.
func cache_key() -> String:
	return _cache_key


## Ensures this matrix's packed arrays are registered in `WorldSimCore`'s native travel cache
## so `WorldSimBackend.agency_step_travelers_batch()` can query it in O(1) without marshaling.
func ensure_native_registered() -> bool:
	if not WorldSimBackend.is_native_available() or _cache_key == "":
		return false
	if _native_registered:
		return true
	var ok: bool = WorldSimBackend.register_travel_matrix({
		"cache_key": _cache_key,
		"n_places": _place_count,
		"n_hubs": _hub_count,
		"place_pos_x": place_pos_x,
		"place_pos_y": place_pos_y,
		"is_hub": is_hub,
		"hub_to_place": hub_to_place,
		"feeder_hub_idx": feeder_hub_idx,
		"feeder_cost": feeder_cost,
		"hub_cost_matrix": hub_cost_matrix,
		"hub_next_hop": hub_next_hop,
		"x_sorted_pos_x": _x_sorted_pos_x,
		"x_sorted_pos_y": _x_sorted_pos_y,
		"x_sorted_idx": _x_sorted_idx,
		"flight_speeds": _flight_speeds,
		"travel_speed_floor": _travel_speed_floor,
	})
	if ok:
		_native_registered = true
	return ok


var _cached_s2_map_n: int = -1
var _cached_s2_map_ref: Dictionary = {}
var _cached_s2_to_mat := PackedInt32Array()


## Returns a cached `s2_place_idx -> mat_idx` lookup table (`-1` when absent from matrix).
func s2_to_mat_idx(s2_place_to_idx: Dictionary, n_s2_places: int) -> PackedInt32Array:
	if _cached_s2_map_n == n_s2_places and is_same(_cached_s2_map_ref, s2_place_to_idx) and _cached_s2_to_mat.size() == n_s2_places:
		return _cached_s2_to_mat
	var arr := PackedInt32Array()
	arr.resize(n_s2_places)
	arr.fill(-1)
	var p2i: Dictionary = _place_id_to_idx
	for pid in s2_place_to_idx:
		var si: int = int(s2_place_to_idx[pid])
		if si >= 0 and si < n_s2_places:
			var mi_v: Variant = p2i.get(pid, null)
			if mi_v != null:
				arr[si] = int(mi_v)
	_cached_s2_map_n = n_s2_places
	_cached_s2_map_ref = s2_place_to_idx
	_cached_s2_to_mat = arr
	return arr


## Returns a diagnostic snapshot of matrix counts, byte footprints, build duration, and cache key.
func stats() -> Dictionary:
	var m_bytes: int = _matrix_bytes()
	var f_bytes: int = _feeder_bytes()
	var total: int = m_bytes + f_bytes + _metadata_packed_bytes()
	return {
		"place_count": _place_count,
		"hub_count": _hub_count,
		"feeder_count": _feeder_count,
		"matrix_bytes": m_bytes,
		"feeder_bytes": f_bytes,
		"flight_matrix_bytes": 0,
		"total_bytes": total,
		"build_ms": _build_ms,
		"cache_key": _cache_key,
	}


# --- Internal query & waypoint helpers ----------------------------------------


func _raw_cost_by_idx(o_idx: int, d_idx: int, realm_index: int) -> float:
	var band: int = mode_band_for_realm(realm_index)
	if band == 0:
		var h_o: int = feeder_hub_idx[o_idx]
		var h_d: int = feeder_hub_idx[d_idx]
		if h_o < 0 or h_d < 0:
			return UNREACHABLE
		var f_o: float = feeder_cost[o_idx]
		var f_d: float = feeder_cost[d_idx]
		if f_o < 0.0 or f_d < 0.0:
			return UNREACHABLE
		var h_cost: float = hub_cost_matrix[h_o * _hub_count + h_d]
		if h_cost < 0.0:
			return UNREACHABLE
		return f_o + h_cost + f_d
	var v_fly: float = _flight_speeds[band]
	if v_fly <= 0.0:
		return UNREACHABLE
	var dx: float = place_pos_x[d_idx] - place_pos_x[o_idx]
	var dy: float = place_pos_y[d_idx] - place_pos_y[o_idx]
	return sqrt(dx * dx + dy * dy) / v_fly


func _build_ground_waypoints(o_idx: int, d_idx: int) -> PackedStringArray:
	var h_o: int = feeder_hub_idx[o_idx]
	var h_d: int = feeder_hub_idx[d_idx]
	if h_o < 0 or h_d < 0:
		return PackedStringArray()
	if hub_cost_matrix[h_o * _hub_count + h_d] < 0.0:
		return PackedStringArray()
	var out := PackedStringArray()
	if is_hub[o_idx] == 0:
		out.append(place_ids[o_idx])
	var cur: int = h_o
	out.append(place_ids[hub_to_place[cur]])
	var steps: int = 0
	while cur != h_d and steps < _hub_count:
		var nxt: int = hub_next_hop[cur * _hub_count + h_d]
		if nxt < 0:
			return PackedStringArray()
		cur = nxt
		out.append(place_ids[hub_to_place[cur]])
		steps += 1
	if cur != h_d:
		return PackedStringArray()
	if is_hub[d_idx] == 0:
		out.append(place_ids[d_idx])
	return out


func _flight_waypoint_indices(o_idx: int, d_idx: int) -> PackedInt32Array:
	var cache_key: int = (o_idx << 32) | (d_idx & 0xFFFFFFFF)
	if _flight_wp_mutex != null:
		_flight_wp_mutex.lock()
	var cached_v: Variant = _flight_wp_cache.get(cache_key, null)
	if _flight_wp_mutex != null:
		_flight_wp_mutex.unlock()
	if cached_v != null:
		return cached_v as PackedInt32Array

	var ox: float = place_pos_x[o_idx]
	var oy: float = place_pos_y[o_idx]
	var dx_pos: float = place_pos_x[d_idx]
	var dy_pos: float = place_pos_y[d_idx]
	var vx: float = dx_pos - ox
	var vy: float = dy_pos - oy
	var len_sq: float = vx * vx + vy * vy
	var out := PackedInt32Array()
	out.append(o_idx)
	if len_sq <= _EPS:
		out.append(d_idx)
		if _flight_wp_mutex != null:
			_flight_wp_mutex.lock()
		if _flight_wp_cache.size() < _MAX_FLIGHT_WP_CACHE:
			_flight_wp_cache[cache_key] = out
		if _flight_wp_mutex != null:
			_flight_wp_mutex.unlock()
		return out

	var dist: float = sqrt(len_sq)
	var n_bins: int = clampi(int(round(dist / 35.0)), 1, 10) if dist >= 25.0 else 0
	if n_bins > 0 and _place_count > 2:
		var best_idx := PackedInt32Array()
		best_idx.resize(n_bins)
		best_idx.fill(-1)
		var best_d2 := PackedFloat32Array()
		best_d2.resize(n_bins)
		var max_corridor: float = maxf(25.0, dist * 0.25)
		var max_corridor_sq: float = max_corridor * max_corridor
		best_d2.fill(max_corridor_sq)
		var inv_len_sq: float = 1.0 / len_sq
		var bin_scale: float = float(n_bins) / 0.90

		# Use X-sorted AABB window when available to skip places outside the flight corridor.
		var use_x_idx: bool = _x_sorted_pos_x.size() == _place_count
		if use_x_idx:
			var pad: float = max_corridor + _EPS
			var min_x: float = minf(ox, dx_pos) - pad
			var max_x: float = maxf(ox, dx_pos) + pad
			var min_y: float = minf(oy, dy_pos) - pad
			var max_y: float = maxf(oy, dy_pos) + pad
			var lo: int = 0
			var hi: int = _place_count
			while lo < hi:
				var mid: int = (lo + hi) >> 1
				if _x_sorted_pos_x[mid] < min_x:
					lo = mid + 1
				else:
					hi = mid
			var k: int = lo
			while k < _place_count:
				var rx: float = _x_sorted_pos_x[k]
				if rx > max_x:
					break
				var ry: float = _x_sorted_pos_y[k]
				if ry >= min_y and ry <= max_y:
					var i: int = _x_sorted_idx[k]
					if i != o_idx and i != d_idx:
						var px: float = rx - ox
						var py: float = ry - oy
						var t: float = (px * vx + py * vy) * inv_len_sq
						if t > 0.05 and t < 0.95:
							var perp_x: float = px - vx * t
							var perp_y: float = py - vy * t
							var d2: float = perp_x * perp_x + perp_y * perp_y
							if d2 < max_corridor_sq:
								var b: int = clampi(int(floor((t - 0.05) * bin_scale)), 0, n_bins - 1)
								var bd: float = best_d2[b]
								if d2 < bd or (d2 == bd and (best_idx[b] < 0 or i < best_idx[b])):
									best_d2[b] = d2
									best_idx[b] = i
				k += 1
		else:
			for i in _place_count:
				if i == o_idx or i == d_idx:
					continue
				var px: float = place_pos_x[i] - ox
				var py: float = place_pos_y[i] - oy
				var t: float = (px * vx + py * vy) * inv_len_sq
				if t <= 0.05 or t >= 0.95:
					continue
				var perp_x: float = px - vx * t
				var perp_y: float = py - vy * t
				var d2: float = perp_x * perp_x + perp_y * perp_y
				if d2 >= max_corridor_sq:
					continue
				var b: int = clampi(int(floor((t - 0.05) * bin_scale)), 0, n_bins - 1)
				if d2 < best_d2[b]:
					best_d2[b] = d2
					best_idx[b] = i

		var prev_idx: int = o_idx
		for b in n_bins:
			var cand: int = best_idx[b]
			if cand >= 0 and cand != prev_idx and cand != d_idx:
				out.append(cand)
				prev_idx = cand
	out.append(d_idx)
	if _flight_wp_mutex != null:
		_flight_wp_mutex.lock()
	if _flight_wp_cache.size() < _MAX_FLIGHT_WP_CACHE:
		_flight_wp_cache[cache_key] = out
	if _flight_wp_mutex != null:
		_flight_wp_mutex.unlock()
	return out


func _build_flight_waypoints(o_idx: int, d_idx: int) -> PackedStringArray:
	var idxs: PackedInt32Array = _flight_waypoint_indices(o_idx, d_idx)
	var out := PackedStringArray()
	var n_wp: int = idxs.size()
	out.resize(n_wp)
	for i in n_wp:
		out[i] = place_ids[idxs[i]]
	return out


func _matrix_bytes() -> int:
	return hub_cost_matrix.size() * 4 + hub_next_hop.size() * 4


func _feeder_bytes() -> int:
	return feeder_hub_idx.size() * 4 + feeder_cost.size() * 4


func _metadata_packed_bytes() -> int:
	return (
		place_continent_ids.size() * 4
		+ place_pos_x.size() * 4
		+ place_pos_y.size() * 4
		+ is_hub.size()
		+ place_to_hub.size() * 4
		+ hub_to_place.size() * 4
		+ _flight_speeds.size() * 4
	)


# --- Internal build & crosswalk helpers ---------------------------------------


static func _compute_cache_key_from_dicts(cont: Dictionary, travel: Dictionary) -> String:
	var map_ver: String = str(cont.get("map_version", ""))
	var places_arr: Array = cont.get("places", []) if cont.get("places") is Array else []
	var routes_arr: Array = cont.get("routes", []) if cont.get("routes") is Array else []
	var travel_hash: String = JSON.stringify(travel, "", true, true).sha256_text()
	if map_ver == "":
		var cont_hash: String = JSON.stringify(
			{"places": places_arr.size(), "routes": routes_arr.size(), "grid": cont.get("grid", [])}, "", true, true
		).sha256_text()
		return "synthetic:%s|%s" % [cont_hash, travel_hash]
	return "%s|%d|%d|%s" % [map_ver, places_arr.size(), routes_arr.size(), travel_hash]


static func _normalize_travel_rules(travel: Dictionary) -> Dictionary:
	var sp_in: Dictionary = travel.get("speed", {}) if travel.get("speed") is Dictionary else {}
	var fl_in: Dictionary = sp_in.get("flight", {}) if sp_in.get("flight") is Dictionary else {}
	var fl_out: Dictionary = {
		"truc_co": float(fl_in.get("truc_co", DEFAULT_FLIGHT_SPEEDS[1])),
		"ket_dan": float(fl_in.get("ket_dan", DEFAULT_FLIGHT_SPEEDS[2])),
		"nguyen_anh": float(fl_in.get("nguyen_anh", DEFAULT_FLIGHT_SPEEDS[3])),
		"hoa_than": float(fl_in.get("hoa_than", DEFAULT_FLIGHT_SPEEDS[4])),
	}
	return {
		"speed": {
			"road": float(sp_in.get("road", DEFAULT_ROAD_SPEED)),
			"sea": float(sp_in.get("sea", DEFAULT_SEA_SPEED)),
			"wilderness": float(sp_in.get("wilderness", DEFAULT_WILD_SPEED)),
			"flight": fl_out,
		},
		"travel_speed_floor": float(travel.get("travel_speed_floor", DEFAULT_TRAVEL_SPEED_FLOOR)),
	}


static func _build_canonical(cont: Dictionary, raw_travel: Dictionary, key: String) -> NpcTravelCostMatrix:
	var t0: int = Time.get_ticks_usec()
	var m: NpcTravelCostMatrix = new()
	m._cache_key = key

	var travel: Dictionary = _normalize_travel_rules(raw_travel)
	var sp: Dictionary = travel["speed"]
	var fl: Dictionary = sp["flight"]
	m._road_speed = maxf(_EPS, float(sp["road"]))
	m._sea_speed = maxf(_EPS, float(sp["sea"]))
	m._wild_speed = maxf(_EPS, float(sp["wilderness"]))
	m._travel_speed_floor = maxf(_EPS, float(travel["travel_speed_floor"]))
	m._flight_speeds = PackedFloat32Array(
		[
			0.0,
			maxf(_EPS, float(fl["truc_co"])),
			maxf(_EPS, float(fl["ket_dan"])),
			maxf(_EPS, float(fl["nguyen_anh"])),
			maxf(_EPS, float(fl["hoa_than"])),
		]
	)

	# 1. Index all named places in deterministic ascending continent integer ID order.
	var raw_places: Array = cont.get("places", []) if cont.get("places") is Array else []
	var by_cid: Dictionary = {}
	var sorted_cids: Array[int] = []
	for raw_p in raw_places:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p
		var cid: int = int(p.get("id", -1))
		if cid < 0 or by_cid.has(cid):
			continue
		by_cid[cid] = p
		sorted_cids.append(cid)
	sorted_cids.sort()

	var n: int = sorted_cids.size()
	m._place_count = n
	m.place_continent_ids.resize(n)
	m.place_ids.resize(n)
	m.place_pos_x.resize(n)
	m.place_pos_y.resize(n)
	m.is_hub.resize(n)
	m.is_hub.fill(0)
	m.place_to_hub.resize(n)
	m.place_to_hub.fill(-1)
	m.feeder_hub_idx.resize(n)
	m.feeder_hub_idx.fill(-1)
	m.feeder_cost.resize(n)
	m.feeder_cost.fill(UNREACHABLE)

	for idx in n:
		var cid: int = sorted_cids[idx]
		var p: Dictionary = by_cid[cid]
		var tile: Array = p.get("tile", [0, 0]) if p.get("tile") is Array else [0, 0]
		var pid: String = "l%d" % (idx + 1)
		m.place_continent_ids[idx] = cid
		m.place_ids[idx] = pid
		m._place_id_to_idx[pid] = idx
		m._continent_id_to_idx[cid] = idx
		m.place_pos_x[idx] = float(tile[0]) if tile.size() >= 1 else 0.0
		m.place_pos_y[idx] = float(tile[1]) if tile.size() >= 2 else 0.0

	# 2. Parse routes using exact ContinentData.trip_seasons(route, travel) and identify on-network hubs.
	var raw_routes: Array = cont.get("routes", []) if cont.get("routes") is Array else []
	var edge_a := PackedInt32Array()
	var edge_b := PackedInt32Array()
	var edge_w := PackedFloat32Array()
	for raw_rt in raw_routes:
		if not (raw_rt is Dictionary):
			continue
		var rt: Dictionary = raw_rt
		var a_cid: int = int(rt.get("a", -1))
		var b_cid: int = int(rt.get("b", -1))
		var a_idx: int = int(m._continent_id_to_idx.get(a_cid, -1))
		var b_idx: int = int(m._continent_id_to_idx.get(b_cid, -1))
		if a_idx < 0 or b_idx < 0 or a_idx == b_idx:
			continue
		var w: float = ContinentData.trip_seasons(rt, travel)
		if w < 0.0 or is_nan(w) or is_inf(w):
			continue
		m.is_hub[a_idx] = 1
		m.is_hub[b_idx] = 1
		edge_a.append(a_idx)
		edge_b.append(b_idx)
		edge_w.append(w)

	var h_count: int = 0
	for idx in n:
		if m.is_hub[idx] == 1:
			m.place_to_hub[idx] = h_count
			m.feeder_hub_idx[idx] = h_count
			m.feeder_cost[idx] = 0.0
			h_count += 1
	m._hub_count = h_count
	m._feeder_count = n - h_count
	m.hub_to_place.resize(h_count)
	var hub_pos_x := PackedFloat32Array()
	var hub_pos_y := PackedFloat32Array()
	hub_pos_x.resize(h_count)
	hub_pos_y.resize(h_count)
	for idx in n:
		var h: int = m.place_to_hub[idx]
		if h >= 0:
			m.hub_to_place[h] = idx
			hub_pos_x[h] = m.place_pos_x[idx]
			hub_pos_y[h] = m.place_pos_y[idx]

	# 3. Build CSR adjacency over hubs (keeping minimum edge weight when parallel routes exist).
	var e_count: int = edge_a.size()
	var deg := PackedInt32Array()
	deg.resize(h_count)
	deg.fill(0)
	for ei in e_count:
		var ha: int = m.place_to_hub[edge_a[ei]]
		var hb: int = m.place_to_hub[edge_b[ei]]
		deg[ha] += 1
		deg[hb] += 1

	var adj_head := PackedInt32Array()
	adj_head.resize(h_count + 1)
	var acc: int = 0
	for h in h_count:
		adj_head[h] = acc
		acc += deg[h]
	adj_head[h_count] = acc

	var adj_to := PackedInt32Array()
	var adj_w := PackedFloat32Array()
	adj_to.resize(acc)
	adj_w.resize(acc)
	var cursor := PackedInt32Array()
	cursor.resize(h_count)
	for h in h_count:
		cursor[h] = adj_head[h]
	for ei in e_count:
		var ha: int = m.place_to_hub[edge_a[ei]]
		var hb: int = m.place_to_hub[edge_b[ei]]
		var w: float = edge_w[ei]
		var pa: int = cursor[ha]
		adj_to[pa] = hb
		adj_w[pa] = w
		cursor[ha] = pa + 1
		var pb: int = cursor[hb]
		adj_to[pb] = ha
		adj_w[pb] = w
		cursor[hb] = pb + 1

	# 4-6. Offload hub Dijkstra, nearest-hub feeder wiring, and X-sorted spatial index to native
	#      `world_core` when available (100% bit-identical to GDScript oracle; < 5 ms vs ~370 ms).
	var built_native: bool = false
	if WorldSimBackend.is_native_available() and n > 0:
		var native_res: Dictionary = WorldSimBackend.build_travel_cost_matrix({
			"cache_key": key,
			"n_places": n,
			"n_hubs": h_count,
			"adj_head": adj_head,
			"adj_to": adj_to,
			"adj_w": adj_w,
			"place_pos_x": m.place_pos_x,
			"place_pos_y": m.place_pos_y,
			"is_hub": m.is_hub,
			"place_to_hub": m.place_to_hub,
			"hub_to_place": m.hub_to_place,
			"wild_speed": m._wild_speed,
			"flight_speeds": m._flight_speeds,
		})
		if (
			not native_res.is_empty()
			and native_res.has("hub_cost_matrix")
			and native_res.has("hub_next_hop")
			and native_res.has("feeder_hub_idx")
			and native_res.has("feeder_cost")
			and native_res.has("x_sorted_idx")
		):
			m.hub_cost_matrix = native_res["hub_cost_matrix"] as PackedFloat32Array
			m.hub_next_hop = native_res["hub_next_hop"] as PackedInt32Array
			m.feeder_hub_idx = native_res["feeder_hub_idx"] as PackedInt32Array
			m.feeder_cost = native_res["feeder_cost"] as PackedFloat32Array
			m._x_sorted_pos_x = native_res["x_sorted_pos_x"] as PackedFloat32Array
			m._x_sorted_pos_y = native_res["x_sorted_pos_y"] as PackedFloat32Array
			m._x_sorted_idx = native_res["x_sorted_idx"] as PackedInt32Array
			m._native_registered = key != ""
			built_native = true

	if not built_native:
		# 4. Run binary-heap Dijkstra from each hub to fill hub_cost_matrix & hub_next_hop
		#    using local refcount-1 PackedArrays (zero member lookup / COW overhead).
		var total_cells: int = h_count * h_count
		var h_cost_mat := PackedFloat32Array()
		var h_next_mat := PackedInt32Array()
		h_cost_mat.resize(total_cells)
		h_next_mat.resize(total_cells)
		h_cost_mat.fill(UNREACHABLE)
		h_next_mat.fill(-1)

		if h_count > 0:
			var dist := PackedFloat32Array()
			dist.resize(h_count)
			var first_hop := PackedInt32Array()
			first_hop.resize(h_count)
			var heap_cap: int = maxi(32, h_count * 2)
			var heap_d := PackedFloat32Array()
			var heap_u := PackedInt32Array()
			heap_d.resize(heap_cap)
			heap_u.resize(heap_cap)

			for src in h_count:
				dist.fill(_INF_COST)
				first_hop.fill(-1)
				dist[src] = 0.0
				first_hop[src] = src
				heap_d[0] = 0.0
				heap_u[0] = src
				var hsize: int = 1

				while hsize > 0:
					var du: float = heap_d[0]
					var u: int = heap_u[0]
					hsize -= 1
					if hsize > 0:
						var ld: float = heap_d[hsize]
						var lu: int = heap_u[hsize]
						var pos: int = 0
						while true:
							var left: int = (pos << 1) + 1
							if left >= hsize:
								break
							var best: int = left
							var right: int = left + 1
							if right < hsize:
								var rd: float = heap_d[right]
								var ld_c: float = heap_d[left]
								if rd < ld_c or (rd == ld_c and heap_u[right] < heap_u[left]):
									best = right
							var bd: float = heap_d[best]
							if bd < ld or (bd == ld and heap_u[best] < lu):
								heap_d[pos] = bd
								heap_u[pos] = heap_u[best]
								pos = best
							else:
								break
						heap_d[pos] = ld
						heap_u[pos] = lu
					if du > dist[u] + _EPS:
						continue
					var u_hop: int = first_hop[u]
					var is_src: bool = u == src
					var e_start: int = adj_head[u]
					var e_end: int = adj_head[u + 1]
					for ei in range(e_start, e_end):
						var v: int = adj_to[ei]
						var nd: float = du + adj_w[ei]
						var dv: float = dist[v]
						if nd <= dv + _EPS:
							var cand_hop: int = v if is_src else u_hop
							if nd < dv - _EPS or first_hop[v] < 0 or cand_hop < first_hop[v]:
								dist[v] = nd
								first_hop[v] = cand_hop
								if hsize >= heap_cap:
									heap_cap *= 2
									heap_d.resize(heap_cap)
									heap_u.resize(heap_cap)
								var ins: int = hsize
								hsize += 1
								while ins > 0:
									var par: int = (ins - 1) >> 1
									var pd: float = heap_d[par]
									if nd < pd or (nd == pd and v < heap_u[par]):
										heap_d[ins] = pd
										heap_u[ins] = heap_u[par]
										ins = par
									else:
										break
								heap_d[ins] = nd
								heap_u[ins] = v

				var row_off: int = src * h_count
				for dst in h_count:
					var dval: float = dist[dst]
					if dval < _INF_COST * 0.5:
						h_cost_mat[row_off + dst] = dval
						h_next_mat[row_off + dst] = first_hop[dst]

		m.hub_cost_matrix = h_cost_mat
		m.hub_next_hop = h_next_mat

		# 5. Connect off-network places to their nearest on-network hub at Euclidean dist / v_wild
		#    using X-sorted hub pruning (early-exits once dx^2 > best_d2; 100% identical nearest hub).
		if h_count > 0:
			var h_order: Array[int] = []
			h_order.resize(h_count)
			for h in h_count:
				h_order[h] = h
			h_order.sort_custom(
				func(a: int, b: int) -> bool:
					var xa: float = hub_pos_x[a]
					var xb: float = hub_pos_x[b]
					return xa < xb if xa != xb else a < b
			)
			var sh_x := PackedFloat32Array()
			var sh_y := PackedFloat32Array()
			var sh_h := PackedInt32Array()
			sh_x.resize(h_count)
			sh_y.resize(h_count)
			sh_h.resize(h_count)
			for k in h_count:
				var hi_id: int = h_order[k]
				sh_x[k] = hub_pos_x[hi_id]
				sh_y[k] = hub_pos_y[hi_id]
				sh_h[k] = hi_id

			var inv_wild: float = 1.0 / m._wild_speed
			var f_hub: PackedInt32Array = m.feeder_hub_idx
			var f_cost: PackedFloat32Array = m.feeder_cost
			m.feeder_hub_idx = PackedInt32Array()
			m.feeder_cost = PackedFloat32Array()
			for idx in n:
				if m.is_hub[idx] == 1:
					continue
				var px: float = m.place_pos_x[idx]
				var py: float = m.place_pos_y[idx]
				var lo: int = 0
				var hi: int = h_count
				while lo < hi:
					var mid: int = (lo + hi) >> 1
					if sh_x[mid] < px:
						lo = mid + 1
					else:
						hi = mid
				var best_h: int = -1
				var best_d2: float = _INF_COST
				var r_i: int = lo
				while r_i < h_count:
					var dx: float = sh_x[r_i] - px
					var dx2: float = dx * dx
					if dx2 > best_d2:
						break
					var dy: float = sh_y[r_i] - py
					var d2: float = dx2 + dy * dy
					var hid: int = sh_h[r_i]
					if d2 < best_d2 or (d2 == best_d2 and (best_h < 0 or hid < best_h)):
						best_d2 = d2
						best_h = hid
					r_i += 1
				var l_i: int = lo - 1
				while l_i >= 0:
					var dx: float = px - sh_x[l_i]
					var dx2: float = dx * dx
					if dx2 > best_d2:
						break
					var dy: float = sh_y[l_i] - py
					var d2: float = dx2 + dy * dy
					var hid: int = sh_h[l_i]
					if d2 < best_d2 or (d2 == best_d2 and (best_h < 0 or hid < best_h)):
						best_d2 = d2
						best_h = hid
					l_i -= 1
				if best_h >= 0:
					f_hub[idx] = best_h
					f_cost[idx] = sqrt(best_d2) * inv_wild
			m.feeder_hub_idx = f_hub
			m.feeder_cost = f_cost

		# 6. Build X-sorted spatial index for fast flight corridor AABB queries.
		if n > 0:
			var x_order: Array[int] = []
			x_order.resize(n)
			for idx in n:
				x_order[idx] = idx
			var px_ref: PackedFloat32Array = m.place_pos_x
			x_order.sort_custom(
				func(a: int, b: int) -> bool:
					var xa: float = px_ref[a]
					var xb: float = px_ref[b]
					return xa < xb if xa != xb else a < b
			)
			m._x_sorted_pos_x.resize(n)
			m._x_sorted_pos_y.resize(n)
			m._x_sorted_idx.resize(n)
			for k in n:
				var pi: int = x_order[k]
				m._x_sorted_pos_x[k] = m.place_pos_x[pi]
				m._x_sorted_pos_y[k] = m.place_pos_y[pi]
				m._x_sorted_idx[k] = pi

	m._build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return m


func _matches_db_crosswalk(db: WorldDB) -> bool:
	if db == null:
		return true
	var places_tbl: Dictionary = db.table_view("places")
	var n_places: int = places_tbl.size()
	if n_places == 0:
		return true
	var db_id: int = db.get_instance_id()
	if n_places >= _place_count and _verified_db_refs.has(db_id):
		var entry: Array = _verified_db_refs[db_id] as Array
		if int(entry[1]) == n_places and is_same((entry[0] as WeakRef).get_ref(), db):
			return true
	for raw_pid in places_tbl:
		var raw_rec: Variant = places_tbl[raw_pid]
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		if not rec.has("continent_id"):
			continue
		var cid: int = int(rec["continent_id"])
		var expected_idx: int = int(_continent_id_to_idx.get(cid, -1))
		if expected_idx < 0:
			continue
		var pid: String = raw_pid if raw_pid is String else str(rec.get("id", raw_pid))
		if pid != place_ids[expected_idx]:
			return false
	if n_places >= _place_count:
		if _verified_db_refs.size() >= 16:
			_verified_db_refs.clear()
		_verified_db_refs[db_id] = [weakref(db), n_places]
	return true


func _clone_with_db_crosswalk(db: WorldDB) -> NpcTravelCostMatrix:
	var view: NpcTravelCostMatrix = (get_script() as GDScript).new()
	# Share read-only packed arrays directly (copy-on-write: 0 B extra matrix RAM).
	view.place_continent_ids = place_continent_ids
	view.place_pos_x = place_pos_x
	view.place_pos_y = place_pos_y
	view.is_hub = is_hub
	view.place_to_hub = place_to_hub
	view.hub_to_place = hub_to_place
	view.feeder_hub_idx = feeder_hub_idx
	view.feeder_cost = feeder_cost
	view.hub_cost_matrix = hub_cost_matrix
	view.hub_next_hop = hub_next_hop
	view._continent_id_to_idx = _continent_id_to_idx
	view._place_count = _place_count
	view._hub_count = _hub_count
	view._feeder_count = _feeder_count
	view._flight_speeds = _flight_speeds
	view._road_speed = _road_speed
	view._sea_speed = _sea_speed
	view._wild_speed = _wild_speed
	view._travel_speed_floor = _travel_speed_floor
	view._build_ms = _build_ms
	view._cache_key = _cache_key
	view._x_sorted_pos_x = _x_sorted_pos_x
	view._x_sorted_pos_y = _x_sorted_pos_y
	view._x_sorted_idx = _x_sorted_idx
	view._flight_wp_cache = {}
	view._flight_wp_mutex = Mutex.new()
	view._native_registered = _native_registered

	view.place_ids = place_ids.duplicate()
	view._place_id_to_idx = {}
	for raw_rec in db.all("places"):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec
		if not rec.has("continent_id"):
			continue
		var cid: int = int(rec["continent_id"])
		var idx: int = int(_continent_id_to_idx.get(cid, -1))
		if idx < 0:
			continue
		var pid: String = str(rec.get("id", ""))
		if pid == "":
			continue
		view.place_ids[idx] = pid
		view._place_id_to_idx[pid] = idx
	# Preserve canonical fallback IDs for any continent places absent from a partial test DB.
	for idx in _place_count:
		var pid: String = view.place_ids[idx]
		if not view._place_id_to_idx.has(pid):
			view._place_id_to_idx[pid] = idx
	return view
