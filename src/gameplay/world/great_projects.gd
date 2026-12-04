class_name GreatProjects
extends RefCounted
## Pure-RefCounted catalogue loader, static-geography eligibility evaluator, record factory,
## and Year-0 landmark initializer for Great Projects (Đại Công Trình — System #49;
## `design/gdd/great-projects.md`, `ADR-0008`, `ADR-0011`, `ADR-0012`, `ADR-0014`).
##
## Reads `assets/data/great_projects.json` (`schema_version: 1`) and static geography
## (`world_continent.json`, `world_provinces.json`) strictly through frozen [GameData]
## without mutating frozen containers, opening files via [FileAccess], or touching `design/`.
## Static geography lookups (`biome`, `elevation_km`, `land`, `elev_max`, site tiles) are
## weak-cached per `GameData` instance inside a [Mutex]-guarded index mirroring [DaoWay].
##
## Usage:
## [codeblock]
## var errs: PackedStringArray = GreatProjects.validate_config(gd)
## var eligible: Array[String] = GreatProjects.eligible_kinds(gd, db, place)
## var seeded: int = GreatProjects.init_starting_projects(gd, db)
## [/codeblock]

## DataRegistry stem for Great Projects configuration (`assets/data/great_projects.json`).
const DATA_FILE := "great_projects"
## WorldDB table name (22nd table, prefix `"x"`).
const TABLE := "great_projects"

## Axis 1 — Standing condition enum values (`great-projects.md` States and Transitions).
const STANDING_UNBUILT := "unbuilt"
const STANDING_INTACT := "intact"
const STANDING_UNPAID := "unpaid"
const STANDING_DAMAGED := "damaged"

## Axis 2 — Work phase enum values.
const PHASE_IDLE := "idle"
const PHASE_FUNDING := "funding"
const PHASE_BUILDING := "building"

## Axis 2 — Work mode enum values.
const MODE_NONE := ""
const MODE_STAGE := "stage"
const MODE_REFINEMENT := "refinement"
const MODE_REPAIR := "repair"

const _VALID_STANDING := {
	STANDING_UNBUILT: true,
	STANDING_INTACT: true,
	STANDING_UNPAID: true,
	STANDING_DAMAGED: true,
}
const _VALID_PHASES := {
	PHASE_IDLE: true,
	PHASE_FUNDING: true,
	PHASE_BUILDING: true,
}
const _VALID_MODES := {
	MODE_NONE: true,
	MODE_STAGE: true,
	MODE_REFINEMENT: true,
	MODE_REPAIR: true,
}

## Canonical 10 project kind keys matching `assets/map/places/stages/manifest.json`.
const CANONICAL_KINDS: Array[String] = [
	"tu_linh_dai_tran",
	"linh_mach_cu",
	"linh_dien",
	"thien_the",
	"thuong_hoi_quan",
	"hai_de",
	"ho_thanh_dai_tran",
	"tang_kinh_cac",
	"dan_lo",
	"tinh_that",
]

const _REQUIRED_CONSTANTS: Array[String] = [
	"g_stage", "g_refine", "track_surcharge", "cost_int_guard", "u_gp", "ruin_seasons",
	"gp_invest_share", "min_pledge", "gp_cp_per_lt", "gp_st_lt_unit", "gp_st_cap_season",
	"patron_threshold_frac", "patron_lt_abs", "bm_floor", "realm_fee_scale",
	"openness_fee_mult", "friendly_standing", "honored_standing", "hostile_threshold",
	"p_base", "repair_frac", "gp_start_treasury_mult", "gp_npc_refine_max_seasons",
]

const _INT_RECORD_FIELDS: Array[String] = [
	"continent_id", "stage", "refinement", "damaged_stage", "target_cost",
	"pool_lt", "player_pledged_stage", "seasons_left", "unpaid_seasons", "completed_year",
]
const _OPT_INT_RECORD_FIELDS: Array[String] = [
	"pending_npc_alloc", "pending_upkeep",
]

## Default signed-64-bit integer overflow guard (`10^15`) applied in float64 strictly before int conversion.
const DEFAULT_COST_INT_GUARD: int = 1000000000000000
## Upkeep priority index in `SectWorks.upkeep` (strictly last, after `ProvinceBuildings.PRIORITY` indices `0..3`; R2 note #3).
const UPKEEP_PRIORITY_INDEX: int = 4

## Per-DB pending shock queue `{db_id: Array[{province_id: String, cause: String}]}` consumed by S6 step 5.
static var _pending_shocks: Dictionary = {}

const _GEO_SITE_KINDS: Array[String] = ["spirit_vein", "hot_spring", "lava_vent", "beast_lair"]
const _MAX_GEO_CACHE: int = 64

static var _geo_mutex: Mutex = Mutex.new()
static var _geo_cache: Dictionary = {}   # gd.get_instance_id() -> {wc_src, wp_src, places_by_cid, provs_by_id, provs_by_key, site_tiles}
static var _last_geo_gd_id: int = 0
static var _last_geo_idx: Dictionary = {}
static var _last_geo_frozen: bool = false

const STAGE_MANIFEST_PATH := "res://assets/map/places/stages/manifest.json"
static var _stage_manifest_loaded: bool = false
static var _stage_manifest_idx: Dictionary = {}   # "<cid>:<kind>:<stage>" -> {file, tile, size_tiles}
## Per-WorldDB cached static/dynamic eligibility split for on-continent places.
## Evicted on WorldDB teardown via [method evict_db_cache].
static var _place_elig_cache: Dictionary = {}
const _MAX_PLACE_ELIG_DBS: int = 32

## Canonical backend refusal reason -> Tier-1 `gp.refusal.*` localization key (`UX A3`, `ADR-0010`).
const _REFUSAL_LOC_KEYS := {
	"below_min_pledge": "gp.refusal.below_min_pledge",
	"exceeds_remaining": "gp.refusal.exceeds_remaining",
	"insufficient_stones": "gp.refusal.insufficient_stones",
	"hostile_or_war": "gp.refusal.hostile_or_war",
	"sect_closed": "gp.refusal.sect_closed",
	"province_project_busy": "gp.refusal.province_project_busy",
	"look_only_lock": "gp.refusal.look_only_lock",
	"away": "gp.refusal.away",
	"ineligible_terrain": "gp.refusal.ineligible_terrain",
	"ineligible_kind": "gp.refusal.ineligible_terrain",
	"no_eligible_kinds": "gp.refusal.ineligible_terrain",
	"abode_requirements_not_met": "gp.refusal.grade_or_density_low",
	"grade_or_density_low": "gp.refusal.grade_or_density_low",
	"not_authorized": "gp.refusal.not_authorized",
	"monument_unpaid": "gp.refusal.monument_unpaid",
	"monument_incomplete": "gp.refusal.monument_incomplete",
	"not_funding": "gp.refusal.not_funding",
	"pool_already_full": "gp.refusal.pool_already_full",
	"not_owner": "gp.refusal.not_owner",
	"needs_repair": "gp.refusal.needs_repair",
	"max_stage_reached": "gp.refusal.max_stage_reached",
	"not_damaged": "gp.refusal.not_damaged",
	"project_already_active": "gp.refusal.project_already_active",
}


## Clears the weak-cached static geography index, stage manifest cache, and transient shock queues.
static func clear_cache() -> void:
	_geo_mutex.lock()
	_geo_cache.clear()
	_last_geo_gd_id = 0
	_last_geo_idx = {}
	_last_geo_frozen = false
	_stage_manifest_loaded = false
	_stage_manifest_idx.clear()
	_geo_mutex.unlock()
	_pending_shocks.clear()
	_place_elig_cache.clear()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_pending_shocks.erase(db_id)
	_place_elig_cache.erase(db_id)


# --- Catalogue & Config Accessors ---------------------------------------------------------

## Returns the parsed root dictionary of `assets/data/great_projects.json`, or `{}` if absent.
static func cfg(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(DATA_FILE):
		return {}
	return gd.file(DATA_FILE)


## Returns the shared F1–F6 `constants` dictionary from `great_projects.json`.
static func constants(gd: GameData) -> Dictionary:
	var c: Variant = cfg(gd).get("constants", null)
	return c as Dictionary if c is Dictionary else {}


## Returns the `kinds` dictionary mapping project key -> definition dictionary.
static func kinds(gd: GameData) -> Dictionary:
	var k: Variant = cfg(gd).get("kinds", null)
	return k as Dictionary if k is Dictionary else {}


## Returns the ordered list of configured project kind keys.
static func kind_order(gd: GameData) -> Array[String]:
	var out: Array[String] = []
	var ks: Dictionary = kinds(gd)
	var seen: Dictionary = {}
	var raw_order: Variant = cfg(gd).get("kind_order", null)
	if raw_order is Array:
		for raw_k in raw_order as Array:
			var k: String = str(raw_k)
			if ks.has(k) and not seen.has(k):
				seen[k] = true
				out.append(k)
	var rest: Array[String] = []
	for k in ks.keys():
		var ks_str: String = str(k)
		if not seen.has(ks_str):
			rest.append(ks_str)
	rest.sort()
	for k in rest:
		out.append(k)
	return out


## Returns the definition dictionary for project kind [param k], or `{}` if unknown.
static func kind_def(gd: GameData, k: String) -> Dictionary:
	var d: Variant = kinds(gd).get(k, null)
	return d as Dictionary if d is Dictionary else {}


## Returns the number of named visual stages `N_k` for project kind [param k] (arbitrary length).
static func stage_count(gd: GameData, k: String) -> int:
	var st: Variant = kind_def(gd, k).get("stages", null)
	return (st as Array).size() if st is Array else 0


## Alias of [method stage_count] returning `N_k` for project kind [param k].
static func max_stages(gd: GameData, k: String) -> int:
	return stage_count(gd, k)


## Returns true iff project kind [param k] is Upkept (`maintenance == "upkept"`).
static func is_upkept(gd: GameData, k: String) -> bool:
	return str(kind_def(gd, k).get("maintenance", "")) == "upkept"


## Returns true iff project kind [param k] is Permanent (`maintenance == "permanent"`).
static func is_permanent(gd: GameData, k: String) -> bool:
	return str(kind_def(gd, k).get("maintenance", "")) == "permanent"


## Returns the `starting_projects` array of curated Year-0 landmarks.
static func starting_projects_cfg(gd: GameData) -> Array:
	var sp: Variant = cfg(gd).get("starting_projects", null)
	return sp as Array if sp is Array else []


## Returns any authored `place_overrides` kind keys for static integer [param continent_id].
static func place_overrides_for(gd: GameData, continent_id: int) -> Array[String]:
	var out: Array[String] = []
	if continent_id < 0:
		return out
	var ov_v: Variant = cfg(gd).get("place_overrides", null)
	if not (ov_v is Dictionary):
		return out
	var raw_list: Variant = (ov_v as Dictionary).get(str(continent_id), null)
	if not (raw_list is Array):
		return out
	var ks: Dictionary = kinds(gd)
	for raw_k in raw_list as Array:
		var k: String = str(raw_k)
		if ks.has(k) and not out.has(k):
			out.append(k)
	return out


## Validates `assets/data/great_projects.json` loaded in [param gd] against schema,
## F1–F6 constants, 10 canonical kinds, R2 Note #2 (no `miasma_*` token), `place_overrides`,
## and `starting_projects`. Returns an empty [PackedStringArray] when valid.
static func validate_config(gd: GameData) -> PackedStringArray:
	var errs := PackedStringArray()
	var doc: Dictionary = cfg(gd)
	if doc.is_empty():
		errs.append("great_projects.json is missing from GameData")
		return errs
	var json_err: String = DataRegistry.validate_json_value(doc, "great_projects")
	if json_err != "":
		errs.append("non-JSON value in great_projects: %s" % json_err)
	var sv: Variant = doc.get("schema_version", null)
	if not DataRegistry.is_json_int(sv) or int(sv) < 1:
		errs.append("great_projects.schema_version must be an integer >= 1")
	var consts: Dictionary = constants(gd)
	for ck in _REQUIRED_CONSTANTS:
		if not consts.has(ck):
			errs.append("great_projects.constants missing required key '%s'" % ck)
	var p_base_v: Variant = consts.get("p_base", null)
	if not (p_base_v is Dictionary):
		errs.append("great_projects.constants.p_base must be a Dictionary")
	else:
		var pb: Dictionary = p_base_v as Dictionary
		for cause in ["beast_tide", "conquest", "war_raid"]:
			if not pb.has(cause):
				errs.append("great_projects.constants.p_base missing '%s'" % cause)
	var ks: Dictionary = kinds(gd)
	for req_k in CANONICAL_KINDS:
		if not ks.has(req_k):
			errs.append("great_projects.kinds missing canonical kind '%s'" % req_k)
	var upkept_count: int = 0
	var perm_count: int = 0
	for raw_k in ks.keys():
		var k: String = str(raw_k)
		var kd_v: Variant = ks[raw_k]
		if not (kd_v is Dictionary):
			errs.append("great_projects.kinds.%s must be a Dictionary" % k)
			continue
		var kd: Dictionary = kd_v as Dictionary
		var maint: String = str(kd.get("maintenance", ""))
		if maint == "upkept":
			upkept_count += 1
			if kd.has("upkept") and not bool(kd["upkept"]):
				errs.append("great_projects.kinds.%s maintenance='upkept' disagrees with upkept=false" % k)
		elif maint == "permanent":
			perm_count += 1
			if kd.has("upkept") and bool(kd["upkept"]):
				errs.append("great_projects.kinds.%s maintenance='permanent' disagrees with upkept=true" % k)
		else:
			errs.append("great_projects.kinds.%s invalid maintenance '%s'" % [k, maint])
		if int(kd.get("c0", 0)) <= 0:
			errs.append("great_projects.kinds.%s c0 must be > 0" % k)
		if int(kd.get("seas0", 0)) < 1:
			errs.append("great_projects.kinds.%s seas0 must be >= 1" % k)
		if float(kd.get("g_stage", 0.0)) <= 1.0:
			errs.append("great_projects.kinds.%s g_stage must be > 1.0" % k)
		if int(kd.get("fee_base", -1)) < 0:
			errs.append("great_projects.kinds.%s fee_base must be >= 0" % k)
		var st_v: Variant = kd.get("stages", null)
		if not (st_v is Array) or (st_v as Array).is_empty():
			errs.append("great_projects.kinds.%s stages must be a non-empty Array" % k)
		else:
			var st_arr: Array = st_v as Array
			for idx in st_arr.size():
				if not (st_arr[idx] is Dictionary):
					errs.append("great_projects.kinds.%s.stages[%d] must be a Dictionary" % [k, idx])
		var elig_v: Variant = kd.get("eligibility", null)
		if not (elig_v is Dictionary):
			errs.append("great_projects.kinds.%s.eligibility must be a Dictionary" % k)
		elif _contains_substring(elig_v, "miasma"):
			errs.append("great_projects.kinds.%s.eligibility contains forbidden non-existent token 'miasma'" % k)
	if ks.size() == 10 and (upkept_count != 4 or perm_count != 6):
		errs.append("great_projects.kinds expected 4 upkept / 6 permanent (got %d / %d)" % [upkept_count, perm_count])
	var ov_v: Variant = doc.get("place_overrides", {})
	if not (ov_v is Dictionary):
		errs.append("great_projects.place_overrides must be a Dictionary")
	else:
		var ov: Dictionary = ov_v as Dictionary
		for cid_key in ov.keys():
			if not str(cid_key).is_valid_int():
				errs.append("great_projects.place_overrides key '%s' must be an integer string" % str(cid_key))
			var arr_v: Variant = ov[cid_key]
			if not (arr_v is Array):
				errs.append("great_projects.place_overrides.%s must be an Array" % str(cid_key))
			else:
				for rk in arr_v as Array:
					if not ks.has(str(rk)):
						errs.append("great_projects.place_overrides.%s references unknown kind '%s'" % [str(cid_key), str(rk)])
	var sp_v: Variant = doc.get("starting_projects", [])
	if not (sp_v is Array):
		errs.append("great_projects.starting_projects must be an Array")
	else:
		var seen_cids: Dictionary = {}
		for idx in (sp_v as Array).size():
			var raw_sp: Variant = (sp_v as Array)[idx]
			if not (raw_sp is Dictionary):
				errs.append("great_projects.starting_projects[%d] must be a Dictionary" % idx)
				continue
			var sp: Dictionary = raw_sp as Dictionary
			var cid_v: Variant = sp.get("continent_id", null)
			if not DataRegistry.is_json_int(cid_v) or int(cid_v) < 0:
				errs.append("great_projects.starting_projects[%d] invalid continent_id" % idx)
				continue
			var cid: int = int(cid_v)
			if seen_cids.has(cid):
				errs.append("great_projects.starting_projects duplicate continent_id %d" % cid)
			seen_cids[cid] = true
			var sk: String = str(sp.get("kind", ""))
			if not ks.has(sk):
				errs.append("great_projects.starting_projects[%d] unknown kind '%s'" % [idx, sk])
				continue
			var stg: int = int(sp.get("stage", 0))
			var n_k: int = stage_count(gd, sk)
			if stg < 1 or stg > n_k:
				errs.append("great_projects.starting_projects[%d] stage %d out of [1, %d] for '%s'" % [idx, stg, n_k, sk])
	return errs


# --- Static Geography Weak Cache (R2 Note #1) ---------------------------------------------

## Returns read-only static geography fields (`biome`, `elevation_km`, `port`, `coast`, `river`,
## `density`, `tile`) for [param place], preferring runtime record fields and falling back to
## weak-cached `world_continent.json` indexed by `continent_id`.
static func place_static_geo(gd: GameData, place: Dictionary) -> Dictionary:
	var cid: int = int(place.get("continent_id", -1))
	var sgeo: Dictionary = {}
	if cid >= 0 and gd != null:
		var idx: Dictionary = _geo_index(gd)
		var pmap: Dictionary = idx.get("places_by_cid", {})
		var hit: Variant = pmap.get(cid, null)
		if hit is Dictionary:
			sgeo = hit as Dictionary
	var tile_v: Variant = place.get("tile", sgeo.get("tile", null))
	var tile_vec: Vector2i = _parse_tile(tile_v)
	return {
		"biome": str(place.get("biome", sgeo.get("biome", ""))),
		"elevation_km": float(place.get("elevation_km", sgeo.get("elevation_km", 0.0))),
		"port": bool(place.get("port", sgeo.get("port", false))),
		"coast": bool(place.get("coast", sgeo.get("coast", false))),
		"river": bool(place.get("river", sgeo.get("river", false))),
		"density": float(place.get("density", sgeo.get("density", 0.0))),
		"tile": tile_vec,
		"has_tile": tile_vec.x >= 0 and tile_vec.y >= 0,
		"in_continent": not sgeo.is_empty(),
	}


## Returns read-only static geography fields (`land`, `elev_max`, `river_tiles`, `coast`) for
## [param province], preferring runtime fields and falling back to weak-cached
## `world_provinces.json` indexed by numeric province id (`"v83"` -> `83`) or `key`.
static func province_static_geo(gd: GameData, province: Dictionary) -> Dictionary:
	var sgeo: Dictionary = {}
	if not province.is_empty() and gd != null:
		var idx: Dictionary = _geo_index(gd)
		var pid_num: int = _province_num_id(str(province.get("id", "")))
		if pid_num >= 0:
			var by_id: Dictionary = idx.get("provs_by_id", {})
			var hit: Variant = by_id.get(pid_num, null)
			if hit is Dictionary:
				sgeo = hit as Dictionary
		if sgeo.is_empty():
			var pkey: String = str(province.get("key", ""))
			if pkey != "":
				var by_key: Dictionary = idx.get("provs_by_key", {})
				var khit: Variant = by_key.get(pkey, null)
				if khit is Dictionary:
					sgeo = khit as Dictionary
	var land_v: Variant = province.get("land", sgeo.get("land", {}))
	var land_d: Dictionary = land_v as Dictionary if land_v is Dictionary else {}
	return {
		"land": land_d,
		"elev_max": float(province.get("elev_max", sgeo.get("elev_max", 0.0))),
		"river_tiles": int(province.get("river_tiles", sgeo.get("river_tiles", 0))),
		"coast": bool(province.get("coast", sgeo.get("coast", false))),
	}


static func _geo_index(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null:
		return {}
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_geo_mutex.lock()
	if gid == _last_geo_gd_id and _last_geo_frozen and is_frz and not _last_geo_idx.is_empty() \
			and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var fast_idx: Dictionary = _last_geo_idx
		_geo_mutex.unlock()
		return fast_idx
	_geo_mutex.unlock()

	var wc_src: Dictionary = gd.file(ContinentData.DATA_FILE) if gd.registry.has_file(ContinentData.DATA_FILE) else {}
	var wp_src: Dictionary = gd.file("world_provinces") if gd.registry.has_file("world_provinces") else {}
	_geo_mutex.lock()
	var existing: Variant = _geo_cache.get(gid, null)
	if existing is Dictionary:
		var ed: Dictionary = existing as Dictionary
		if is_same(ed.get("wc_src", null), wc_src) and is_same(ed.get("wp_src", null), wp_src):
			_last_geo_gd_id = gid
			_last_geo_idx = ed
			_last_geo_frozen = is_frz
			_geo_mutex.unlock()
			return ed
	_geo_mutex.unlock()

	var built: Dictionary = _build_geo_index(wc_src, wp_src)
	_geo_mutex.lock()
	if _geo_cache.size() >= _MAX_GEO_CACHE:
		var dead_ids: Array = []
		for cached_gid in _geo_cache.keys():
			if not is_instance_id_valid(int(cached_gid)):
				dead_ids.append(cached_gid)
		for dead_id in dead_ids:
			_geo_cache.erase(dead_id)
		if _geo_cache.size() >= _MAX_GEO_CACHE:
			_geo_cache.clear()
	_geo_cache[gid] = built
	_last_geo_gd_id = gid
	_last_geo_idx = built
	_last_geo_frozen = is_frz
	_geo_mutex.unlock()
	return built


static func _build_geo_index(wc_src: Dictionary, wp_src: Dictionary) -> Dictionary:
	var places_by_cid: Dictionary = {}
	var site_tiles: Dictionary = {}
	for sk in _GEO_SITE_KINDS:
		site_tiles[sk] = PackedVector2Array()
	var wc_places: Variant = wc_src.get("places", null)
	if wc_places is Array:
		for raw_p in wc_places as Array:
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			var cid: int = int(p.get("id", -1))
			if cid < 0:
				continue
			var tv: Vector2i = _parse_tile(p.get("tile", null))
			var pk: String = str(p.get("kind", ""))
			places_by_cid[cid] = {
				"biome": str(p.get("biome", "")),
				"elevation_km": float(p.get("elevation_km", 0.0)),
				"port": bool(p.get("port", false)),
				"coast": bool(p.get("coast", false)),
				"river": bool(p.get("river", false)),
				"density": float(p.get("density", 0.0)),
				"tile": tv,
				"kind": pk,
			}
			if site_tiles.has(pk) and tv.x >= 0 and tv.y >= 0:
				var arr: PackedVector2Array = site_tiles[pk]
				arr.append(Vector2(float(tv.x), float(tv.y)))
				site_tiles[pk] = arr
	var provs_by_id: Dictionary = {}
	var provs_by_key: Dictionary = {}
	var wp_provs: Variant = wp_src.get("provinces", null)
	if wp_provs is Array:
		for raw_pr in wp_provs as Array:
			if not (raw_pr is Dictionary):
				continue
			var pr: Dictionary = raw_pr as Dictionary
			var pid: int = int(pr.get("id", -1))
			var pkey: String = str(pr.get("key", ""))
			var land_v: Variant = pr.get("land", {})
			var entry := {
				"land": land_v as Dictionary if land_v is Dictionary else {},
				"elev_max": float(pr.get("elev_max", 0.0)),
				"river_tiles": int(pr.get("river_tiles", 0)),
				"coast": bool(pr.get("coast", false)),
				"key": pkey,
			}
			if pid >= 0:
				provs_by_id[pid] = entry
			if pkey != "":
				provs_by_key[pkey] = entry
	return {
		"wc_src": wc_src,
		"wp_src": wp_src,
		"places_by_cid": places_by_cid,
		"provs_by_id": provs_by_id,
		"provs_by_key": provs_by_key,
		"site_tiles": site_tiles,
	}


# --- Record Access, Sorting, Normalization & Factory --------------------------------------

## Returns the Great Project record anchored at [param place_id], or `{}` if none exists.
static func place_record(db: WorldDB, place_id: String) -> Dictionary:
	if db == null or place_id == "":
		return {}
	return db.get_record(TABLE, place_id)


## Alias of [method place_record].
static func record_for_place(db: WorldDB, place_id: String) -> Dictionary:
	return place_record(db, place_id)


## Returns all records in `db.all("great_projects")` sorted deterministically by ascending
## numeric `continent_id` (falling back to lexicographical `place_id` for synthetic records).
static func sorted_records(db: WorldDB) -> Array:
	if db == null:
		return []
	var list: Array = db.all(TABLE).duplicate()
	list.sort_custom(_compare_records)
	return list


## Returns all Great Project records located inside [param province_id], in deterministic order.
static func province_records(db: WorldDB, province_id: String) -> Array:
	var out: Array = []
	if db == null or province_id == "":
		return out
	for rec_v in sorted_records(db):
		if rec_v is Dictionary and str((rec_v as Dictionary).get("province_id", "")) == province_id:
			out.append(rec_v)
	return out


## Returns true iff any Great Project in [param province_id] (optionally excluding
## [param exclude_place_id]) currently has `work_phase != "idle"`.
static func has_active_work_in_province(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	if db == null or province_id == "":
		return false
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != province_id:
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if exclude_place_id != "" and pid == exclude_place_id:
			continue
		if str(rec.get("work_phase", PHASE_IDLE)) != PHASE_IDLE:
			return true
	return false


## Alias of [method has_active_work_in_province].
static func province_has_active_work(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return has_active_work_in_province(db, province_id, exclude_place_id)


## Builds a canonical orthogonal Great Project record (`great-projects.md` Rule 14).
static func make_record(place_id: String, continent_id: int, province_id: String, kind: String, stage: int = 0, opts: Dictionary = {}) -> Dictionary:
	var stg: int = maxi(0, stage)
	var default_standing: String = STANDING_INTACT if stg >= 1 else STANDING_UNBUILT
	var rec := {
		"id": place_id,
		"place_id": place_id,
		"continent_id": continent_id,
		"province_id": province_id,
		"kind": kind,
		"stage": stg,
		"refinement": maxi(0, int(opts.get("refinement", 0))),
		"standing_state": str(opts.get("standing_state", default_standing)),
		"work_phase": str(opts.get("work_phase", PHASE_IDLE)),
		"work_mode": str(opts.get("work_mode", MODE_NONE)),
		"damaged_stage": maxi(0, int(opts.get("damaged_stage", 0))),
		"target_cost": maxi(0, int(opts.get("target_cost", 0))),
		"pool_lt": maxi(0, int(opts.get("pool_lt", 0))),
		"player_pledged_stage": maxi(0, int(opts.get("player_pledged_stage", 0))),
		"seasons_left": maxi(0, int(opts.get("seasons_left", 0))),
		"unpaid_seasons": maxi(0, int(opts.get("unpaid_seasons", 0))),
		"patron_ids": {},
		"pledges_total": {},
		"owner_player_id": str(opts.get("owner_player_id", "")),
		"founder_sect_id": str(opts.get("founder_sect_id", "")),
		"completed_year": maxi(0, int(opts.get("completed_year", 0))),
	}
	var raw_patrons: Variant = opts.get("patron_ids", null)
	if raw_patrons is Dictionary:
		for pk in (raw_patrons as Dictionary).keys():
			if bool((raw_patrons as Dictionary)[pk]):
				rec["patron_ids"][str(pk)] = true
	var raw_pledges: Variant = opts.get("pledges_total", null)
	if raw_pledges is Dictionary:
		for pk in (raw_pledges as Dictionary).keys():
			var pv: Variant = (raw_pledges as Dictionary)[pk]
			if typeof(pv) in [TYPE_INT, TYPE_FLOAT]:
				rec["pledges_total"][str(pk)] = maxi(0, int(pv))
	return normalize_record(rec)


## Idempotently coerces a Great Project record's integer fields, map values, and enum defaults
## back to canonical types after JSON deserialization (`ADR-0011`). Mutates and returns [param rec].
static func normalize_record(rec: Dictionary) -> Dictionary:
	var pid: String = str(rec.get("place_id", rec.get("id", "")))
	rec["id"] = pid
	rec["place_id"] = pid
	if not rec.has("continent_id"):
		rec["continent_id"] = -1
	for k in _INT_RECORD_FIELDS:
		if rec.has(k):
			var v: Variant = rec[k]
			if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				rec[k] = int(v)
			elif v is String and (v as String).is_valid_int():
				rec[k] = (v as String).to_int()
			else:
				rec[k] = -1 if k == "continent_id" else 0
		else:
			rec[k] = -1 if k == "continent_id" else 0
	rec["stage"] = maxi(0, int(rec["stage"]))
	rec["refinement"] = maxi(0, int(rec["refinement"]))
	rec["damaged_stage"] = maxi(0, int(rec["damaged_stage"]))
	rec["target_cost"] = maxi(0, int(rec["target_cost"]))
	rec["pool_lt"] = maxi(0, int(rec["pool_lt"]))
	rec["player_pledged_stage"] = maxi(0, int(rec["player_pledged_stage"]))
	rec["seasons_left"] = maxi(0, int(rec["seasons_left"]))
	rec["unpaid_seasons"] = maxi(0, int(rec["unpaid_seasons"]))
	rec["completed_year"] = maxi(0, int(rec["completed_year"]))

	rec["province_id"] = str(rec.get("province_id", ""))
	rec["kind"] = str(rec.get("kind", ""))
	rec["owner_player_id"] = str(rec.get("owner_player_id", ""))
	rec["founder_sect_id"] = str(rec.get("founder_sect_id", ""))

	var ss: String = str(rec.get("standing_state", STANDING_INTACT if int(rec["stage"]) >= 1 else STANDING_UNBUILT))
	if not _VALID_STANDING.has(ss):
		ss = STANDING_INTACT if int(rec["stage"]) >= 1 else STANDING_UNBUILT
	rec["standing_state"] = ss

	var wp: String = str(rec.get("work_phase", PHASE_IDLE))
	if not _VALID_PHASES.has(wp):
		wp = PHASE_IDLE
	rec["work_phase"] = wp

	var wm: String = str(rec.get("work_mode", MODE_NONE))
	if not _VALID_MODES.has(wm):
		wm = MODE_NONE
	rec["work_mode"] = wm

	var clean_patrons: Dictionary = {}
	var raw_p: Variant = rec.get("patron_ids", null)
	if raw_p is Dictionary:
		for pk in (raw_p as Dictionary).keys():
			var ks: String = str(pk)
			if ks != "" and bool((raw_p as Dictionary)[pk]):
				clean_patrons[ks] = true
	rec["patron_ids"] = clean_patrons

	var clean_pledges: Dictionary = {}
	var raw_pl: Variant = rec.get("pledges_total", null)
	if raw_pl is Dictionary:
		for pk in (raw_pl as Dictionary).keys():
			var ks: String = str(pk)
			var pv: Variant = (raw_pl as Dictionary)[pk]
			if ks != "" and typeof(pv) in [TYPE_INT, TYPE_FLOAT]:
				clean_pledges[ks] = maxi(0, int(pv))
	rec["pledges_total"] = clean_pledges
	for ok in _OPT_INT_RECORD_FIELDS:
		if rec.has(ok):
			var ov: Variant = rec[ok]
			if typeof(ov) in [TYPE_INT, TYPE_FLOAT]:
				var oi: int = int(ov)
				if oi == 0:
					rec.erase(ok)
				else:
					rec[ok] = oi
			elif ov is String and (ov as String).is_valid_int():
				var oi2: int = (ov as String).to_int()
				if oi2 == 0:
					rec.erase(ok)
				else:
					rec[ok] = oi2
			else:
				rec.erase(ok)
	return rec


## Idempotently ensures additive `gp_st_season: int` and `gp_st_raw_used: Dictionary`
## (`sect_id: String -> int >= 0`) exist on a player `"people"` record (`ADR-0011`).
static func ensure_player_gp_fields(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var s_v: Variant = rec.get("gp_st_season", -1)
	if typeof(s_v) in [TYPE_INT, TYPE_FLOAT]:
		rec["gp_st_season"] = int(s_v)
	else:
		rec["gp_st_season"] = -1
	var clean: Dictionary = {}
	var raw_u: Variant = rec.get("gp_st_raw_used", null)
	if raw_u is Dictionary:
		for k in (raw_u as Dictionary).keys():
			var ks: String = str(k)
			var uv: Variant = (raw_u as Dictionary)[k]
			if ks != "" and typeof(uv) in [TYPE_INT, TYPE_FLOAT]:
				clean[ks] = maxi(0, int(uv))
	rec["gp_st_raw_used"] = clean


# --- Quantified Runtime Eligibility & Dedicated Monument Slot Checks ----------------------

## Evaluates all eligible Great Project kinds for [param place_or_id] (a place [Dictionary]
## or runtime `place_id` [String]) in optional [param province_or_id] (resolved automatically
## via `place.province_id` when omitted). Honors both Rule 3 quantified predicates (reading
## static geography from `world_continent.json` / `world_provinces.json` via frozen [GameData])
## and `great_projects.json` `place_overrides`, returning canonical ordered kind keys.
static func eligible_kinds(gd: GameData, db: WorldDB, place_or_id: Variant, province_or_id: Variant = null, opts: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	if gd == null:
		return out
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return out
	var province: Dictionary = _resolve_province(db, place, province_or_id)
	var cid: int = int(place.get("continent_id", -1))
	var overrides: Array[String] = place_overrides_for(gd, cid)
	var override_set: Dictionary = {}
	for ok in overrides:
		override_set[ok] = true
	for k in kind_order(gd):
		if override_set.has(k) or _matches_kind_predicate(gd, db, place, province, kind_def(gd, k), opts):
			out.append(k)
	return out


## Evaluates strictly whether [param place_or_id] satisfies the quantified Rule 3 predicate
## for project kind [param kind] (ignoring `place_overrides`).
static func is_kind_eligible_by_predicate(gd: GameData, db: WorldDB, place_or_id: Variant, kind: String, province_or_id: Variant = null, opts: Dictionary = {}) -> bool:
	if gd == null or kind == "":
		return false
	var kd: Dictionary = kind_def(gd, kind)
	if kd.is_empty():
		return false
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return false
	var province: Dictionary = _resolve_province(db, place, province_or_id)
	return _matches_kind_predicate(gd, db, place, province, kd, opts)


## Checks dedicated monument slot availability & province concurrency (`great-projects.md` Rule 2,
## `AC-GP-02`). Ordinary province building slots (`6/6` settled or `1/1` `wild_slots`) NEVER block
## a Great Project slot; enforces max `1` monument per place and (when [param check_province_work]
## is true) max `1` active `work_phase != "idle"` order per province.
static func can_host_project(gd: GameData, db: WorldDB, place_or_id: Variant, kind: String = "", check_province_work: bool = true, opts: Dictionary = {}) -> Dictionary:
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place"}
	var place_id: String = str(place.get("id", ""))
	var province: Dictionary = _resolve_province(db, place, null)
	var province_id: String = str(province.get("id", place.get("province_id", "")))

	# Dedicated 1-per-place monument slot check (independent of ordinary province building slots).
	if db != null and place_id != "":
		var existing: Dictionary = place_record(db, place_id)
		if not existing.is_empty():
			var st: String = str(existing.get("standing_state", STANDING_UNBUILT))
			var stg: int = int(existing.get("stage", 0))
			var wp: String = str(existing.get("work_phase", PHASE_IDLE))
			var pool: int = int(existing.get("pool_lt", 0))
			var occupied: bool = (st != STANDING_UNBUILT) or (stg > 0) or (wp != PHASE_IDLE) or (pool > 0)
			if occupied:
				return {"ok": false, "reason": "place_has_project"}

	if check_province_work and db != null and province_id != "":
		if has_active_work_in_province(db, province_id, place_id):
			return {"ok": false, "reason": "province_project_busy"}

	var elig: Array[String] = eligible_kinds(gd, db, place, province, opts)
	if kind != "":
		if not elig.has(kind):
			return {"ok": false, "reason": "ineligible_kind"}
	elif elig.is_empty():
		return {"ok": false, "reason": "no_eligible_kinds"}
	return {"ok": true, "reason": ""}


# --- Year-0 Curated Landmarks Initialization (Rule 5, AC-GP-03) ---------------------------

## Deterministically seeds the curated Year-0 `starting_projects` from `assets/data/great_projects.json`
## into `db`'s `"great_projects"` table without drawing RNG or mutating Season-0 spirit-stone mine output.
## Returns the number of landmarks initialized.
static func init_starting_projects(gd: GameData, db: WorldDB) -> int:
	if gd == null or db == null:
		return 0
	var raw_list: Array = starting_projects_cfg(gd)
	if raw_list.is_empty():
		return 0
	var place_by_cid: Dictionary = {}
	for p_v in db.all("places"):
		if p_v is Dictionary:
			var p: Dictionary = p_v as Dictionary
			if p.has("continent_id"):
				place_by_cid[int(p["continent_id"])] = p
	var sect_by_key: Dictionary = {}
	for s_v in db.all("sects"):
		if s_v is Dictionary:
			var s: Dictionary = s_v as Dictionary
			var skey: String = str(s.get("key", ""))
			if skey != "":
				sect_by_key[skey] = str(s.get("id", ""))
	var start_year: int = 1200
	if gd.registry != null and gd.registry.has_file("world_history"):
		start_year = int(gd.file("world_history").get("start_year", 1200))

	var entries: Array = raw_list.duplicate()
	entries.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a as Dictionary if a is Dictionary else {}
		var db_e: Dictionary = b as Dictionary if b is Dictionary else {}
		return int(da.get("continent_id", -1)) < int(db_e.get("continent_id", -1)))

	var created: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var cid: int = int(entry.get("continent_id", -1))
		var kind: String = str(entry.get("kind", ""))
		var stage: int = int(entry.get("stage", 0))
		var n_k: int = stage_count(gd, kind)
		if cid < 0 or n_k <= 0 or stage < 1 or stage > n_k:
			push_warning("GreatProjects.init_starting_projects: invalid entry cid=%d kind='%s' stage=%d" % [cid, kind, stage])
			continue
		var place_v: Variant = place_by_cid.get(cid, null)
		if not (place_v is Dictionary):
			push_warning("GreatProjects.init_starting_projects: missing place for continent_id=%d" % cid)
			continue
		var place: Dictionary = place_v as Dictionary
		var place_id: String = str(place.get("id", ""))
		var province_id: String = str(place.get("province_id", ""))
		if place_id == "":
			continue
		var founder_key: String = str(entry.get("founder_sect_key", ""))
		var founder_sect_id: String = str(sect_by_key.get(founder_key, "")) if founder_key != "" else ""
		var completed_year: int = int(entry.get("completed_year", start_year if stage >= n_k else 0))
		var rec: Dictionary = make_record(place_id, cid, province_id, kind, stage, {
			"standing_state": STANDING_INTACT,
			"work_phase": PHASE_IDLE,
			"work_mode": MODE_NONE,
			"founder_sect_id": founder_sect_id,
			"completed_year": completed_year,
		})
		db.put(TABLE, rec)
		created += 1
	return created


# --- Deterministic Arithmetic & Integer Cash/In-Kind Splits -------------------------------

## Deterministic half-up integer rounding matching Character Stats and `great-projects.md` Formulas.
static func round_half_up(x: float) -> int:
	return int(floor(x + 0.5 + 1e-6))


## Returns the configured 64-bit integer overflow pre-clamp guard (`cost_int_guard`, default `10^15`).
static func cost_int_guard(gd: GameData) -> int:
	if gd == null:
		return DEFAULT_COST_INT_GUARD
	return int(constants(gd).get("cost_int_guard", DEFAULT_COST_INT_GUARD))


## Unified exact integer cash vs in-kind split (`cash_amt + kind_amt == amt` identically;
## `great-projects.md` Rules 7, 10, 13, F2, F3, `AC-GP-15`).
static func split_cash_kind(amt: int, goods_frac: float = 0.5) -> Dictionary:
	if amt <= 0:
		return {"cash": 0, "kind": 0}
	var cash_frac: float = clampf(1.0 - goods_frac, 0.0, 1.0)
	var cash_amt: int = clampi(round_half_up(float(amt) * cash_frac), 0, amt)
	return {"cash": cash_amt, "kind": amt - cash_amt}


static func _clamp_cost_int(raw: float, guard: int) -> int:
	if is_nan(raw) or is_inf(raw) or raw >= float(guard):
		return guard
	if raw <= 0.0:
		return 0
	return mini(guard, round_half_up(raw))


# --- Holder Resolution, Free Levels & Effective Monument State ----------------------------

## Deterministic monument owner resolution (`great-projects.md` Rule 7, `AC-GP-14`):
## 1. Phase-2 pre-sect player own ground (`record.owner_player_id != ""` and `place.sect_id == ""`) -> `"player:" + owner_player_id`.
## 2. Wilderness unheld landmark (`province.kind == "wilderness"` and `place.holder == ""`) -> `""` (never `region.holder`).
## 3. Otherwise -> active `ProvinceBuildings.payer(db, province)` (or `""` if inactive/unheld).
static func gp_holder(db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> String:
	if place.is_empty():
		return ""
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = record
	if rec.is_empty() and db != null and pid != "":
		rec = place_record(db, pid)
	var owner_pid: String = str(rec.get("owner_player_id", ""))
	if owner_pid != "" and str(place.get("sect_id", "")) == "":
		return "player:" + owner_pid
	var prov: Dictionary = province
	if prov.is_empty() and db != null:
		prov = _resolve_province(db, place, null)
	if str(prov.get("kind", "")) == "wilderness" and str(place.get("holder", "")) == "":
		return ""
	if db == null or prov.is_empty():
		return ""
	var payer_id: String = ProvinceBuildings.payer(db, prov)
	if payer_id == "":
		return ""
	var s: Dictionary = db.peek_record("sects", payer_id)
	if not s.is_empty() and str(s.get("status", "active")) != "active":
		return ""
	return payer_id


## Classifies a resolved [method gp_holder] string into `"unheld"`, `"player"`, or `"sect"`.
static func holder_kind(holder_id: String) -> String:
	if holder_id == "":
		return "unheld"
	if holder_id.begins_with("player:"):
		return "player"
	return "sect"


## Returns the holder sect's `Institutions` level (`SectEconomy.effective_level` for great sects
## with `invested` data, else `sect.levels.institutions`).
static func institutions_level(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	if sect.is_empty():
		return 0.0
	var inv_v: Variant = sect.get("invested", null)
	if str(sect.get("kind", "")) == "great" and inv_v is Dictionary and not (inv_v as Dictionary).is_empty() \
			and gd != null and db != null and gd.registry != null and gd.registry.has_file("sects_members"):
		return SectEconomy.effective_level(gd, db, sect, "institutions")
	return float(Dictionary(sect.get("levels", {})).get("institutions", 0.0))


## Computes `free_lvl = ceil(I_holder / 2)` for a sect's `Institutions` level (`sects.md` F2, F1).
static func free_level_from_institutions(i_lvl: float) -> int:
	return maxi(0, int(ceil(maxf(0.0, i_lvl) * 0.5 - 1e-9)))


## Resolves `free_lvl` for [param place]: `g_abode + 2` on Phase-2 player ground, `wild_free_level` (`3`)
## on unheld sites, or `ceil(I_holder / 2)` for sect-held monuments.
static func free_level_for(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> int:
	var c: Dictionary = constants(gd)
	var holder: String = gp_holder(db, place, province, record)
	if holder == "":
		return int(c.get("wild_free_level", 3))
	if holder.begins_with("player:"):
		var owner_id: String = holder.substr(7)
		var qi_v: Variant = place.get("qi", null)
		var g: int = 0
		if qi_v is Dictionary:
			var qi: Dictionary = qi_v as Dictionary
			var ab_rec: Dictionary = CaveAbode.home_rec(qi, owner_id)
			g = CaveAbode.grade_of(ab_rec)
			if g <= 0:
				var raw_ab: Variant = qi.get("abode", null)
				if raw_ab is Dictionary and str((raw_ab as Dictionary).get("owner", "")) == owner_id:
					g = CaveAbode.grade_of(raw_ab as Dictionary)
		return maxi(1, g) + int(c.get("abode_free_level_offset", 2))
	if db == null:
		return 0
	var sect: Dictionary = db.peek_record("sects", holder)
	if sect.is_empty():
		return 0
	return free_level_from_institutions(institutions_level(gd, db, sect))


## Returns effective standing stage (`0` when `"unbuilt"` or `"unpaid"`, `stage - 1` when `"damaged"`,
## full `stage` when `"intact"`).
static func effective_stage(rec: Dictionary) -> int:
	if rec.is_empty():
		return 0
	var st: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var s: int = int(rec.get("stage", 0))
	if st == STANDING_UNBUILT or st == STANDING_UNPAID or s <= 0:
		return 0
	if st == STANDING_DAMAGED:
		return maxi(0, s - 1)
	return s


## Returns effective refinement tier (`0` unless `"intact"` at `stage >= N_k`).
static func effective_refinement(gd: GameData, rec: Dictionary) -> int:
	if rec.is_empty():
		return 0
	if str(rec.get("standing_state", STANDING_UNBUILT)) != STANDING_INTACT:
		return 0
	var n_k: int = stage_count(gd, str(rec.get("kind", "")))
	if n_k <= 0 or int(rec.get("stage", 0)) < n_k:
		return 0
	return maxi(0, int(rec.get("refinement", 0)))


## True iff [param rec] is `"intact"` and has completed all `N_k` named stages (Signature Perk active).
static func is_complete_active(gd: GameData, rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	var n_k: int = stage_count(gd, str(rec.get("kind", "")))
	return n_k > 0 and str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_INTACT and effective_stage(rec) >= n_k


## Alias of [method is_complete_active] (Story 003 / Formula F4 contract).
static func is_perk_active(gd: GameData, rec: Dictionary) -> bool:
	return is_complete_active(gd, rec)


# --- Formula F1: Stage & Refinement Cost and Duration -------------------------------------

## Returns unsurcharged IEEE-754 float64 `base_cost(k, e)` for step [param e] (`1..N_k` named stages,
## `N_k + R` uncapped Refinement Tiers).
static func base_cost(gd: GameData, k: String, e: int) -> float:
	if gd == null or e < 1:
		return 0.0
	var kd: Dictionary = kind_def(gd, k)
	if kd.is_empty():
		return 0.0
	var c0: float = float(kd.get("c0", 0))
	if c0 <= 0.0:
		return 0.0
	var n_k: int = stage_count(gd, k)
	if n_k <= 0:
		return 0.0
	var c: Dictionary = constants(gd)
	var g_s: float = float(kd.get("g_stage", c.get("g_stage", 2.2)))
	var g_r: float = float(c.get("g_refine", 2.5))
	if e <= n_k:
		return c0 * pow(g_s, float(e - 1))
	var base_n: float = c0 * pow(g_s, float(n_k - 1))
	return base_n * pow(g_r, float(e - n_k))


## Formula F1: surcharged cost of step [param e] (`1..inf`) at [param free_lvl], pre-clamped in float64
## against `cost_int_guard` (`10^15`) strictly BEFORE integer conversion (`AC-GP-04`).
static func stage_cost(gd: GameData, k: String, e: int, free_lvl: int) -> int:
	var bc: float = base_cost(gd, k, e)
	if bc <= 0.0:
		return 0
	var guard: int = cost_int_guard(gd)
	if is_nan(bc) or is_inf(bc) or bc >= float(guard):
		return guard
	var ts: float = float(constants(gd).get("track_surcharge", 2.0))
	var over: int = maxi(0, e - free_lvl)
	var sur: float = 1.0 if over == 0 else pow(ts, float(over))
	var raw: float = bc * sur
	return _clamp_cost_int(raw, guard)


## Formula F1: construction duration in seasons for step [param e] (`1..inf`).
static func build_seasons(gd: GameData, k: String, e: int) -> int:
	if gd == null or e < 1:
		return 1
	var kd: Dictionary = kind_def(gd, k)
	if kd.is_empty():
		return 1
	var seas0: int = int(kd.get("seas0", 2))
	var n_k: int = stage_count(gd, k)
	if n_k <= 0 or e <= n_k:
		return maxi(1, seas0 + e - 1)
	return maxi(1, seas0 + n_k - 1 + ((e - n_k + 1) / 2))


# --- Formula F2: Seasonal Upkeep & Priority-4 Sect Billing --------------------------------

## Cumulative unsurcharged `C_base(k, s, R)` in float64 (early-exits safely at overflow guard).
static func cumulative_base_cost(gd: GameData, k: String, s: int, r: int = 0) -> float:
	if gd == null or s <= 0:
		return 0.0
	var n_k: int = stage_count(gd, k)
	if n_k <= 0:
		return 0.0
	var c: Dictionary = constants(gd)
	var u_gp: float = maxf(float(c.get("u_gp", 0.005)), 1e-12)
	# Divide by (u_gp * 0.1) so even at maximum tho_cut = 0.90, raw_pg = u_gp * total * 0.10 >= cost_int_guard before early-exit.
	var guard_cap: float = float(cost_int_guard(gd)) / (u_gp * 0.1)
	var s_clamped: int = mini(s, n_k)
	var total: float = 0.0
	for i in range(1, s_clamped + 1):
		total += base_cost(gd, k, i)
		if is_nan(total) or is_inf(total) or total >= guard_cap:
			return total
	if s_clamped == n_k and r > 0:
		for ri in range(1, r + 1):
			total += base_cost(gd, k, n_k + ri)
			if is_nan(total) or is_inf(total) or total >= guard_cap:
				return total
	return total


## Formula F2: sect-held seasonal upkeep in spirit stones (`0` for all 6 Permanent kinds or `s == 0`),
## pre-clamped in float64 to `cost_int_guard` (`10^15`) (`AC-GP-05`).
static func upkeep_season(gd: GameData, k: String, s: int, r: int = 0) -> int:
	if gd == null or s <= 0 or not is_upkept(gd, k):
		return 0
	var u_gp: float = float(constants(gd).get("u_gp", 0.005))
	var raw: float = u_gp * cumulative_base_cost(gd, k, s, r)
	return _clamp_cost_int(raw, cost_int_guard(gd))


## Formula F2: Phase-2 Player Own Ground seasonal upkeep with Earth purity `tho_cut`,
## pre-clamped in float64 to `cost_int_guard` (`10^15`) (`AC-GP-05`).
static func upkeep_player_ground(gd: GameData, k: String, s: int, r: int, tho_purity: float) -> int:
	if gd == null or s <= 0 or not is_upkept(gd, k):
		return 0
	var u_gp: float = float(constants(gd).get("u_gp", 0.005))
	var raw_upkeep: float = u_gp * cumulative_base_cost(gd, k, s, r)
	var tho_per: float = 0.004
	if gd.registry != null and gd.registry.has_file(MapWorks.DATA_FILE):
		tho_per = float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004))
	var tho_cut: float = clampf(tho_purity * tho_per, 0.0, 0.9)
	var raw_pg: float = raw_upkeep * (1.0 - tho_cut)
	var guard: int = cost_int_guard(gd)
	if is_nan(raw_pg) or is_inf(raw_pg) or raw_pg >= float(guard):
		return guard
	var snapped: float = snappedf(raw_pg, 0.000001)
	return maxi(1, mini(guard, int(ceil(snapped))))


## Returns `{sect_id: [[rec, total_amt, cash_amt, kind_amt], ...]}` sparsely over `db.table("great_projects")`
## sorted by ascending numeric `continent_id` (priority index `4` in `SectWorks.upkeep`, R2 note #3).
static func upkeep_bills_by_sect(gd: GameData, db: WorldDB, goods_frac: float = 0.5) -> Dictionary:
	var out: Dictionary = {}
	if gd == null or db == null or db.count(TABLE) == 0:
		return out
	for rec_v in sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var stg: int = int(rec.get("stage", 0))
		if stg <= 0 or str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_UNBUILT:
			continue
		var kind: String = str(rec.get("kind", ""))
		if not is_upkept(gd, kind):
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty():
			continue
		var vid: String = str(rec.get("province_id", place.get("province_id", "")))
		var prov: Dictionary = db.peek_record(Provinces.TABLE, vid) if vid != "" else {}
		var holder: String = gp_holder(db, place, prov, rec)
		if holder == "" or holder.begins_with("player:"):
			continue
		var amt: int = upkeep_season(gd, kind, stg, int(rec.get("refinement", 0)))
		if amt <= 0:
			continue
		var sp: Dictionary = split_cash_kind(amt, goods_frac)
		var row: Array = [rec, amt, int(sp.cash), int(sp.kind)]
		var bucket: Variant = out.get(holder, null)
		if bucket == null:
			out[holder] = [row]
		else:
			(bucket as Array).append(row)
	return out


## Returns the total Great Project seasonal upkeep (cash + in-kind) billed to [param sect_id].
static func sect_upkeep_due(gd: GameData, db: WorldDB, sect_id: String) -> float:
	if gd == null or db == null or sect_id == "" or db.count(TABLE) == 0:
		return 0.0
	var rows_v: Variant = upkeep_bills_by_sect(gd, db).get(sect_id, null)
	if not (rows_v is Array):
		return 0.0
	var total: float = 0.0
	for row in rows_v as Array:
		total += float((row as Array)[1])
	return total


# --- Formula F3: Shared Construction Pool & NPC Treasury-Rule Allocation ------------------

## Pure Formula F3 bounded allocation math: computes `npc_alloc`, `gp_cash`, and `gp_kind` strictly bounded
## by `WorldMoney._treasury_rule`'s already-clamped `burned` cash leg (zero double-burn, zero unbacked `pool_lt`).
static func compute_npc_allocation(gd: GameData, t_track: float, burned: float, goods_frac: float, rem_lt: int) -> Dictionary:
	if rem_lt <= 0 or t_track <= 0.0 or burned <= 0.0:
		return {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "funded_track": 0.0}
	var cash_frac: float = maxf(1.0 - goods_frac, 1e-9)
	var funded_track: float = minf(t_track, burned / cash_frac)
	var gp_share: float = float(constants(gd).get("gp_invest_share", 0.25))
	var npc_alloc_raw: int = mini(rem_lt, int(floor(gp_share * funded_track)))
	if npc_alloc_raw <= 0:
		return {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "funded_track": funded_track}
	var gp_cash: int = mini(int(floor(burned)), round_half_up(float(npc_alloc_raw) * cash_frac))
	var npc_alloc: int = mini(npc_alloc_raw, int(floor(float(gp_cash) / cash_frac + 1e-9)))
	var gp_kind: int = npc_alloc - gp_cash
	return {"npc_alloc": npc_alloc, "gp_cash": gp_cash, "gp_kind": gp_kind, "funded_track": funded_track}


## Pre-indexes all Great Project records once per season for `WorldMoney._treasury_rule()`
## (`sorted_recs`, `by_holder`, `busy_provs`, `occupied_places`) so `plan_sect_allocation()` avoids
## repeated `O(S * G)` table scans while preserving exact `sorted_records()` deterministic order.
static func build_allocation_ctx(db: WorldDB) -> Dictionary:
	var s_recs: Array = sorted_records(db)
	var by_holder: Dictionary = {}
	var busy_provs: Dictionary = {}
	var occupied_places: Dictionary = {}
	if db == null:
		return {"sorted_recs": s_recs, "by_holder": by_holder, "busy_provs": busy_provs, "occupied_places": occupied_places}
	for rec_v in s_recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var st: String = str(rec.get("standing_state", STANDING_UNBUILT))
		var stg: int = int(rec.get("stage", 0))
		var wp: String = str(rec.get("work_phase", PHASE_IDLE))
		var pool: int = int(rec.get("pool_lt", 0))
		if st != STANDING_UNBUILT or stg > 0 or wp != PHASE_IDLE or pool > 0:
			occupied_places[pid] = true
		if wp != PHASE_IDLE:
			var rvid: String = str(rec.get("province_id", ""))
			if rvid != "":
				var bp_v: Variant = busy_provs.get(rvid)
				if bp_v == null:
					busy_provs[rvid] = {pid: true}
				else:
					(bp_v as Dictionary)[pid] = true
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty():
			continue
		var prov: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", place.get("province_id", ""))))
		var hsid: String = gp_holder(db, place, prov, rec)
		if hsid != "":
			var h_v: Variant = by_holder.get(hsid)
			if h_v == null:
				by_holder[hsid] = [[rec, place, prov]]
			else:
				(h_v as Array).append([rec, place, prov])
	return {
		"sorted_recs": s_recs,
		"by_holder": by_holder,
		"busy_provs": busy_provs,
		"occupied_places": occupied_places,
	}


static func _ctx_province_busy(db: WorldDB, gp_ctx: Variant, vid: String, exclude_pid: String = "") -> bool:
	if vid == "":
		return false
	if gp_ctx is Dictionary:
		var bp_v: Variant = ((gp_ctx as Dictionary).get("busy_provs", {}) as Dictionary).get(vid)
		if not (bp_v is Dictionary):
			return false
		var bp: Dictionary = bp_v as Dictionary
		if exclude_pid == "":
			return not bp.is_empty()
		return bp.size() > (1 if bp.has(exclude_pid) else 0)
	return has_active_work_in_province(db, vid, exclude_pid)


static func _ctx_place_occupied(db: WorldDB, gp_ctx: Variant, pid: String) -> bool:
	if pid == "":
		return false
	if gp_ctx is Dictionary:
		return ((gp_ctx as Dictionary).get("occupied_places", {}) as Dictionary).has(pid)
	var existing: Dictionary = place_record(db, pid)
	if existing.is_empty():
		return false
	var st: String = str(existing.get("standing_state", STANDING_UNBUILT))
	var stg: int = int(existing.get("stage", 0))
	var wp: String = str(existing.get("work_phase", PHASE_IDLE))
	var pool: int = int(existing.get("pool_lt", 0))
	return (st != STANDING_UNBUILT) or (stg > 0) or (wp != PHASE_IDLE) or (pool > 0)


static func _ctx_mark_active(gp_ctx: Variant, vid: String, pid: String, sid: String, rec: Dictionary, place: Dictionary, prov: Dictionary, add_to_holder: bool) -> void:
	if not (gp_ctx is Dictionary):
		return
	var ctx_d: Dictionary = gp_ctx as Dictionary
	if pid != "":
		(ctx_d["occupied_places"] as Dictionary)[pid] = true
	if vid != "" and pid != "":
		var busy_provs: Dictionary = ctx_d["busy_provs"] as Dictionary
		var bp_v: Variant = busy_provs.get(vid)
		if bp_v == null:
			busy_provs[vid] = {pid: true}
		else:
			(bp_v as Dictionary)[pid] = true
	if add_to_holder and sid != "":
		var by_holder: Dictionary = ctx_d["by_holder"] as Dictionary
		var h_v: Variant = by_holder.get(sid)
		if h_v == null:
			by_holder[sid] = [[rec, place, prov]]
		else:
			(h_v as Array).append([rec, place, prov])


static func _eligible_kinds_cached(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary) -> Array[String]:
	if gd == null or place.is_empty():
		return []
	if db == null:
		return eligible_kinds(gd, db, place, province)
	var pid: String = str(place.get("id", ""))
	var cid: int = int(place.get("continent_id", -1))
	if pid == "" or cid < 0:
		return eligible_kinds(gd, db, place, province)
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var n_pl: int = db.count("places")
	var bucket_v: Variant = _place_elig_cache.get(db_id)
	var bucket: Dictionary
	if bucket_v is Dictionary and int((bucket_v as Dictionary).get("gd_id", 0)) == gd_id and int((bucket_v as Dictionary).get("n_places", -1)) == n_pl:
		bucket = bucket_v as Dictionary
	else:
		if _place_elig_cache.size() >= _MAX_PLACE_ELIG_DBS:
			var dead_k: Array = []
			for k in _place_elig_cache:
				if not is_instance_id_valid(int(k)):
					dead_k.append(k)
			for k in dead_k:
				_place_elig_cache.erase(k)
			if _place_elig_cache.size() >= _MAX_PLACE_ELIG_DBS:
				_place_elig_cache.clear()
		bucket = {"gd_id": gd_id, "n_places": n_pl, "entries": {}}
		_place_elig_cache[db_id] = bucket
	var entries: Dictionary = bucket["entries"] as Dictionary
	var pkind: String = str(place.get("kind", ""))
	var mkt_tag: int = 0 if not place.has("market") else (2 if bool(place["market"]) else 1)
	var is_fam: bool = bool(place.get("famous", false))
	var prov_id: String = str(province.get("id", ""))
	var prov_pl_v: Variant = province.get("places", null)
	var n_prov_pl: int = (prov_pl_v as Array).size() if prov_pl_v is Array else 0
	var entry_v: Variant = entries.get(pid)
	var static_kinds: Array[String] = []
	var dyn_specs: Array = []
	var cache_hit: bool = false
	if entry_v is Array:
		var e: Array = entry_v as Array
		if str(e[0]) == pkind and int(e[1]) == mkt_tag and bool(e[2]) == is_fam and str(e[3]) == prov_id and int(e[4]) == n_prov_pl:
			static_kinds = e[5] as Array[String]
			dyn_specs = e[6] as Array
			cache_hit = true
	if not cache_hit:
		static_kinds = []
		dyn_specs = []
		var overrides: Array[String] = place_overrides_for(gd, cid)
		var override_set: Dictionary = {}
		for ok in overrides:
			override_set[ok] = true
		var is_mkt: bool = false
		if mkt_tag == 2:
			is_mkt = true
		elif mkt_tag == 0 and gd.registry != null and gd.registry.has_file("world_generation"):
			var wg_kinds: Dictionary = gd.file("world_generation").get("continent", {}).get("kinds", {})
			is_mkt = bool(Dictionary(wg_kinds.get(pkind, {})).get("market", false))
		var pgeo_loaded: bool = false
		var pgeo: Dictionary = {}
		var vgeo: Dictionary = {}
		var empty_opts: Dictionary = {}
		for k in kind_order(gd):
			if override_set.has(k):
				static_kinds.append(k)
				continue
			var kd: Dictionary = kind_def(gd, k)
			if kd.is_empty():
				continue
			var elig_v: Variant = kd.get("eligibility", null)
			if not (elig_v is Dictionary):
				continue
			var elig: Dictionary = elig_v as Dictionary
			var always_v: Variant = elig.get("always_place_kinds", null)
			if always_v is Array and _str_array_has(always_v as Array, pkind):
				static_kinds.append(k)
				continue
			var allowed_v: Variant = elig.get("place_kinds", null)
			if allowed_v is Array and not (allowed_v as Array).is_empty():
				if not _str_array_has(allowed_v as Array, pkind):
					continue
			if bool(elig.get("require_market", false)) and not is_mkt:
				continue
			var any_v: Variant = elig.get("any_of", null)
			if not (any_v is Array) or (any_v as Array).is_empty():
				static_kinds.append(k)
				continue
			if not pgeo_loaded:
				pgeo = place_static_geo(gd, place)
				vgeo = province_static_geo(gd, province)
				pgeo_loaded = true
			var passed_static: bool = false
			var k_dyn: Array = []
			for raw_clause in any_v as Array:
				if not (raw_clause is Dictionary):
					continue
				var cl: Dictionary = raw_clause as Dictionary
				if bool(cl.get("province_borders_foreign_great_sect", false)) or cl.has("holder_specialty_in"):
					k_dyn.append(cl)
				elif bool(cl.get("phase2_own_ground_blessed_peak", false)):
					continue
				elif _eval_clause(gd, db, place, province, pgeo, vgeo, cl, empty_opts):
					passed_static = true
					break
			if passed_static:
				static_kinds.append(k)
			elif not k_dyn.is_empty():
				dyn_specs.append([k, k_dyn])
		entries[pid] = [pkind, mkt_tag, is_fam, prov_id, n_prov_pl, static_kinds, dyn_specs]
	if dyn_specs.is_empty():
		return static_kinds
	var dyn_pass: Dictionary = {}
	for ds_v in dyn_specs:
		var ds: Array = ds_v as Array
		var dk: String = str(ds[0])
		for raw_dc in ds[1] as Array:
			var dc: Dictionary = raw_dc as Dictionary
			if bool(dc.get("province_borders_foreign_great_sect", false)):
				if _province_borders_foreign_great_sect(db, province):
					dyn_pass[dk] = true
					break
			elif dc.has("holder_specialty_in"):
				var spec_h: String = _holder_specialty(db, place, province)
				if spec_h != "" and _str_array_has(dc["holder_specialty_in"] as Array, spec_h):
					dyn_pass[dk] = true
					break
	if dyn_pass.is_empty():
		return static_kinds
	var static_set: Dictionary = {}
	for sk in static_kinds:
		static_set[sk] = true
	var merged: Array[String] = []
	for k in kind_order(gd):
		if static_set.has(k) or dyn_pass.has(k):
			merged.append(k)
	return merged


## Invoked by `WorldMoney._treasury_rule` for one investing sect: selects or resumes an eligible Great Project,
## queues `pending_npc_alloc` for next season's S6 step (`ADR-0008` D4 1-season lag), and returns
## `{npc_alloc, gp_cash, gp_kind, place_id}` so `_treasury_rule` splits its single `burned` leg without double-burning.
static func plan_sect_allocation(
		gd: GameData,
		db: WorldDB,
		sect: Dictionary,
		t_track: float,
		burned: float,
		goods_frac: float,
		reserve_v: float,
		tr_before: float,
		year: int = 0,
		season_i: int = 0,
		provs_by_payer: Variant = null,
		gp_ctx: Variant = null) -> Dictionary:
	var zero := {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "place_id": ""}
	if gd == null or db == null or sect.is_empty() or t_track <= 0.0 or burned <= 0.0:
		return zero
	var sid: String = str(sect.get("id", ""))
	if sid == "" or str(sect.get("status", "active")) != "active":
		return zero
	var s_state: String = str(sect.get("state", "steady"))
	if s_state == "strained" or s_state == "collapsing":
		return zero
	var wars_v: Variant = sect.get("wars", null)
	if wars_v is Array and not (wars_v as Array).is_empty():
		return zero

	var c: Dictionary = constants(gd)
	var cash_frac: float = maxf(1.0 - goods_frac, 1e-9)
	var funded_track: float = minf(t_track, burned / cash_frac)
	var gp_share: float = float(c.get("gp_invest_share", 0.25))
	var budget_cap: int = int(floor(gp_share * funded_track))
	if budget_cap <= 0:
		return zero

	# 1) Inspect existing Great Projects held by this sect (O(1) via gp_ctx when provided, else sparse scan).
	var held_recs: Array = []
	var funding_rec: Dictionary = {}
	var has_active_work: bool = false
	if gp_ctx is Dictionary:
		var by_h: Dictionary = (gp_ctx as Dictionary).get("by_holder", {}) as Dictionary
		held_recs = by_h.get(sid, []) as Array
		for row_v in held_recs:
			var rec: Dictionary = (row_v as Array)[0] as Dictionary
			var wp: String = str(rec.get("work_phase", PHASE_IDLE))
			if wp != PHASE_IDLE:
				has_active_work = true
				if wp == PHASE_FUNDING and funding_rec.is_empty():
					if str(rec.get("standing_state", STANDING_UNBUILT)) != STANDING_UNPAID:
						var rem_check: int = maxi(0, int(rec.get("target_cost", 0)) - int(rec.get("pool_lt", 0)) - int(rec.get("pending_npc_alloc", 0)))
						if rem_check > 0:
							funding_rec = rec
	else:
		for rec_v in sorted_records(db):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			var place: Dictionary = db.peek_record("places", pid)
			if place.is_empty():
				continue
			var prov: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", place.get("province_id", ""))))
			if gp_holder(db, place, prov, rec) != sid:
				continue
			held_recs.append([rec, place, prov])
			var wp: String = str(rec.get("work_phase", PHASE_IDLE))
			if wp != PHASE_IDLE:
				has_active_work = true
				if wp == PHASE_FUNDING and funding_rec.is_empty():
					if str(rec.get("standing_state", STANDING_UNBUILT)) != STANDING_UNPAID:
						var rem_check: int = maxi(0, int(rec.get("target_cost", 0)) - int(rec.get("pool_lt", 0)) - int(rec.get("pending_npc_alloc", 0)))
						if rem_check > 0:
							funding_rec = rec

	# 2) If no active work is open on any held project and treasury >= gp_start_treasury_mult * reserve_v, open one.
	if funding_rec.is_empty() and not has_active_work:
		var start_mult: float = float(c.get("gp_start_treasury_mult", 1.25))
		if tr_before + 1e-9 >= start_mult * reserve_v:
			funding_rec = _npc_pick_and_open_project(gd, db, sect, held_recs, budget_cap, year, season_i, provs_by_payer, gp_ctx)

	if funding_rec.is_empty():
		return zero
	if str(funding_rec.get("standing_state", STANDING_UNBUILT)) == STANDING_UNPAID:
		return zero

	var pending_prev: int = int(funding_rec.get("pending_npc_alloc", 0))
	var rem_lt: int = maxi(0, int(funding_rec.get("target_cost", 0)) - int(funding_rec.get("pool_lt", 0)) - pending_prev)
	var calc: Dictionary = compute_npc_allocation(gd, t_track, burned, goods_frac, rem_lt)
	var npc_alloc: int = int(calc.npc_alloc)
	if npc_alloc <= 0:
		return zero
	funding_rec["pending_npc_alloc"] = pending_prev + npc_alloc
	return {
		"npc_alloc": npc_alloc,
		"gp_cash": int(calc.gp_cash),
		"gp_kind": int(calc.gp_kind),
		"place_id": str(funding_rec.get("place_id", funding_rec.get("id", ""))),
	}


static func _npc_pick_and_open_project(
		gd: GameData,
		db: WorldDB,
		sect: Dictionary,
		held_recs: Array,
		budget_cap: int,
		year: int,
		season_i: int,
		provs_by_payer: Variant,
		gp_ctx: Variant = null) -> Dictionary:
	var sid: String = str(sect.get("id", ""))
	var free_lvl: int = free_level_from_institutions(institutions_level(gd, db, sect))
	# Priority (1): repair a standing_state == "damaged" monument held by this sect.
	for row_v in held_recs:
		var row: Array = row_v as Array
		var rec: Dictionary = row[0] as Dictionary
		if str(rec.get("standing_state", "")) == STANDING_DAMAGED and int(rec.get("damaged_stage", 0)) >= 1:
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var k: String = str(rec.get("kind", ""))
			var rc: int = repair_cost(gd, k, int(rec.get("damaged_stage", 0)), free_lvl)
			if rc > 0:
				rec["work_phase"] = PHASE_FUNDING
				rec["work_mode"] = MODE_REPAIR
				rec["target_cost"] = rc
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
				return rec

	# Priority (2): continue a partially built intact monument (1 <= stage < N_k).
	var any_incomplete_or_damaged: bool = false
	for row_v in held_recs:
		var row: Array = row_v as Array
		var rec: Dictionary = row[0] as Dictionary
		var k: String = str(rec.get("kind", ""))
		var stg: int = int(rec.get("stage", 0))
		var n_k: int = stage_count(gd, k)
		var ss: String = str(rec.get("standing_state", STANDING_UNBUILT))
		if ss == STANDING_DAMAGED or (stg >= 1 and stg < n_k):
			any_incomplete_or_damaged = true
		if ss == STANDING_INTACT and stg >= 1 and stg < n_k:
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var tc: int = stage_cost(gd, k, stg + 1, free_lvl)
			if tc > 0:
				rec["work_phase"] = PHASE_FUNDING
				rec["work_mode"] = MODE_STAGE
				rec["target_cost"] = tc
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
				return rec

	# Priority (3): found Stage 1 of a monument matching the sect's specialty/primary track in held provinces.
	var plist: Array = []
	if provs_by_payer is Dictionary:
		plist = (provs_by_payer as Dictionary).get(sid, [])
	else:
		plist = ProvinceBuildings.cached_provs_by_payer(db).get(sid, [])
	var sect_spec: String = str(sect.get("specialty", ""))
	var best_score: int = -1
	var best_cid: int = 2147483647
	var best_pid: String = ""
	var best_place: Dictionary = {}
	var best_prov: Dictionary = {}
	var best_kind: String = ""
	for v_v in plist:
		if not (v_v is Dictionary):
			continue
		var v: Dictionary = v_v as Dictionary
		var vid: String = str(v.get("id", ""))
		if vid == "" or _ctx_province_busy(db, gp_ctx, vid):
			continue
		for raw_pid in Array(v.get("places", [])):
			var pid: String = str(raw_pid)
			if _ctx_place_occupied(db, gp_ctx, pid):
				continue
			var place: Dictionary = db.peek_record("places", pid)
			if place.is_empty():
				continue
			if gp_holder(db, place, v) != sid:
				continue
			var elig: Array[String] = _eligible_kinds_cached(gd, db, place, v)
			if elig.is_empty():
				continue
			var cid: int = int(place.get("continent_id", -1))
			var cid_key: int = cid if cid >= 0 else 2147483646
			for k in elig:
				var sc: int = _npc_kind_affinity_score(sect_spec, str(place.get("kind", "")), k)
				var better: bool = false
				if sc > best_score:
					better = true
				elif sc == best_score:
					if cid_key < best_cid or (cid_key == best_cid and pid < best_pid):
						better = true
				if better:
					best_score = sc
					best_cid = cid_key
					best_pid = pid
					best_place = place
					best_prov = v
					best_kind = k
	if best_kind != "" and not best_place.is_empty():
		var tc1: int = stage_cost(gd, best_kind, 1, free_lvl)
		if tc1 > 0:
			var cid_real: int = int(best_place.get("continent_id", -1))
			var best_vid: String = str(best_prov.get("id", ""))
			var existing: Dictionary = place_record(db, best_pid)
			var rec: Dictionary
			if existing.is_empty():
				rec = make_record(best_pid, cid_real, best_vid, best_kind, 0, {
					"standing_state": STANDING_UNBUILT,
					"work_phase": PHASE_FUNDING,
					"work_mode": MODE_STAGE,
					"target_cost": tc1,
					"founder_sect_id": sid,
				})
			else:
				rec = existing
				rec["kind"] = best_kind
				rec["standing_state"] = STANDING_UNBUILT
				rec["work_phase"] = PHASE_FUNDING
				rec["work_mode"] = MODE_STAGE
				rec["target_cost"] = tc1
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				if str(rec.get("founder_sect_id", "")) == "":
					rec["founder_sect_id"] = sid
			db.put(TABLE, rec)
			_ctx_mark_active(gp_ctx, best_vid, best_pid, sid, rec, best_place, best_prov, existing.is_empty())
			_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
			return rec

	# Priority (4): Refinement Tier (only if no incomplete/damaged monument held AND target_cost <= 40 * budget_cap).
	if not any_incomplete_or_damaged:
		var max_seas: int = int(constants(gd).get("gp_npc_refine_max_seasons", 40))
		var max_ref_cost: int = max_seas * budget_cap
		for row_v in held_recs:
			var row: Array = row_v as Array
			var rec: Dictionary = row[0] as Dictionary
			var k: String = str(rec.get("kind", ""))
			var n_k: int = stage_count(gd, k)
			if str(rec.get("standing_state", "")) != STANDING_INTACT or int(rec.get("stage", 0)) < n_k:
				continue
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var e_next: int = n_k + int(rec.get("refinement", 0)) + 1
			var r_cost: int = stage_cost(gd, k, e_next, free_lvl)
			if r_cost > 0 and r_cost <= max_ref_cost:
				rec["work_phase"] = PHASE_FUNDING
				rec["work_mode"] = MODE_REFINEMENT
				rec["target_cost"] = r_cost
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
				return rec
	return {}


static func _npc_kind_affinity_score(sect_specialty: String, place_kind: String, project_kind: String) -> int:
	var score: int = 10
	if place_kind == "great_seat":
		score += 4
	elif place_kind == "minor_seat":
		score += 3
	elif place_kind == "city":
		score += 2
	match sect_specialty:
		"dan_su", "luyen_khi":
			if project_kind == "dan_lo":
				score += 10
		"tran_su":
			if project_kind == "tu_linh_dai_tran" or project_kind == "ho_thanh_dai_tran":
				score += 10
		"linh_thao":
			if project_kind == "linh_dien" or project_kind == "linh_mach_cu":
				score += 10
	return score


# --- Player Pledging, Work Orders & Phase-2 Player Own Ground -----------------------------

## Commits a player pledge of [param amount] spirit stones into the active `"funding"` pool at [param place_id].
## Enforces F3 min/max bounds, non-hostile/non-war gates, `MoneyLedger` `"burn_great_project"` conservation,
## member-only `cp_gain`, persisted seasonal `gp_st_raw_used`, permanent `patron_ids` latch, and immediate
## `"funding" -> "building"` transition when `pool_lt == target_cost` (`AC-GP-07`, `AC-GP-08`).
static func pledge_player(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place_id: String,
		amount: int,
		s_idx: int,
		year: int = 0,
		season_i: int = 0) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Unknown place '%s'." % place_id]}
	var rec: Dictionary = place_record(db, place_id)
	if rec.is_empty() or str(rec.get("work_phase", PHASE_IDLE)) != PHASE_FUNDING:
		return {"ok": false, "reason": "not_funding", "lines": ["No Great Project construction pool is open here."]}
	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt)
	if target_cost <= 0 or rem_lt <= 0:
		return {"ok": false, "reason": "pool_already_full", "lines": ["The construction pool is already funded."]}
	var c: Dictionary = constants(gd)
	var min_p: int = mini(rem_lt, int(c.get("min_pledge", 100)))
	if amount < min_p:
		return {
			"ok": false,
			"reason": "below_min_pledge",
			"min_pledge": min_p,
			"rem_lt": rem_lt,
			"lines": ["Minimum pledge is %d linh thạch." % min_p],
		}
	if amount > rem_lt:
		return {
			"ok": false,
			"reason": "exceeds_remaining",
			"rem_lt": rem_lt,
			"lines": ["Pledge %d exceeds remaining pool requirement %d linh thạch." % [amount, rem_lt]],
		}

	var prov: Dictionary = _resolve_province(db, place, null)
	var holder: String = gp_holder(db, place, prov, rec)
	var hkind: String = holder_kind(holder)
	if hkind == "player":
		if holder != "player:" + player.id:
			return {"ok": false, "reason": "not_owner", "lines": ["This monument belongs to another cultivator's estate."]}
		if player.location_id != place_id:
			return {"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to pledge to your own monument."]}
	elif hkind == "sect":
		var sect: Dictionary = db.peek_record("sects", holder)
		var st_now: float = _player_standing(db, holder, player)
		var hostile_thr: float = float(c.get("hostile_threshold", -30))
		if st_now <= hostile_thr or _is_player_at_war_with(db, player, sect):
			return {"ok": false, "reason": "hostile_or_war", "lines": ["You cannot pledge while hostile or at war with the holding sect."]}

	if player.linh_thach < amount:
		return {"ok": false, "reason": "insufficient_stones", "lines": ["You need %d linh thạch; you have %d." % [amount, player.linh_thach]]}

	var paid: int = MoneyLedger.player_pay(db, player, "", amount, "burn_great_project")
	if paid < amount:
		return {"ok": false, "reason": "insufficient_stones", "lines": ["Could not debit %d linh thạch." % amount]}

	rec["pool_lt"] = mini(target_cost, pool_lt + amount)
	rec["player_pledged_stage"] = int(rec.get("player_pledged_stage", 0)) + amount
	var pledges: Dictionary = rec.get("pledges_total", {})
	var new_total: int = int(pledges.get(player.id, 0)) + amount
	pledges[player.id] = new_total
	rec["pledges_total"] = pledges

	# Permanent Patron latch (current life): survives player_pledged_stage = 0 reset on completion (`AC-GP-08`).
	var patrons: Dictionary = rec.get("patron_ids", {})
	var was_patron: bool = bool(patrons.get(player.id, false))
	var patron_abs: int = int(c.get("patron_lt_abs", 10000))
	var patron_frac: float = float(c.get("patron_threshold_frac", 0.25))
	var stage_thr: int = int(ceil(patron_frac * float(target_cost) - 1e-9))
	if new_total >= patron_abs or int(rec["player_pledged_stage"]) >= stage_thr:
		patrons[player.id] = true
	rec["patron_ids"] = patrons
	var is_patron: bool = bool(patrons.get(player.id, false))
	var newly_patron: bool = is_patron and not was_patron

	# Member-only cp_gain & persisted seasonal st_gain (`AC-GP-07`).
	var cp_gain: int = 0
	var st_gain: float = 0.0
	if hkind == "sect":
		var sm := SectMembers.new(gd, db)
		if player.sect_id == holder:
			cp_gain = int(floor(float(amount) * float(c.get("gp_cp_per_lt", 0.5))))
			if cp_gain > 0:
				var mrec: Dictionary = sm.record(holder, player.id)
				mrec["contribution"] = int(mrec.get("contribution", 0)) + cp_gain
		if player.gp_st_season != s_idx:
			player.gp_st_season = s_idx
			player.gp_st_raw_used = {}
		var cap_raw: int = int(c.get("gp_st_cap_season", 10))
		var unit_lt: int = maxi(1, int(c.get("gp_st_lt_unit", 1000)))
		var used_raw: int = int(player.gp_st_raw_used.get(holder, 0))
		var raw_pts: int = mini(maxi(0, cap_raw - used_raw), amount / unit_lt)
		if raw_pts > 0:
			var cur_st: float = sm.standing(holder, player.id)
			st_gain = float(raw_pts) * (1.0 - maxf(0.0, cur_st) / 100.0)
			var srec: Dictionary = sm.record(holder, player.id)
			srec["standing"] = clampf(cur_st + st_gain, -100.0, 100.0)
			player.gp_st_raw_used[holder] = used_raw + raw_pts

	# Immediate "funding" -> "building" transition when rem_lt hits 0 (countdown starts on next S6 tick).
	var started_building: bool = false
	var seas_left: int = 0
	if int(rec["pool_lt"]) >= target_cost:
		rec["work_phase"] = PHASE_BUILDING
		seas_left = _work_seasons_for(gd, rec)
		rec["seasons_left"] = seas_left
		started_building = true

	db.put(TABLE, rec)
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"amount": amount,
		"pool_lt": int(rec["pool_lt"]),
		"target_cost": target_cost,
		"rem_lt": maxi(0, target_cost - int(rec["pool_lt"])),
		"cp_gain": cp_gain,
		"st_gain": st_gain,
		"is_patron": is_patron,
		"newly_patron": newly_patron,
		"started_building": started_building,
		"seasons_left": seas_left,
		"lines": ["Pledged %d linh thạch to %s (%d / %d LT)." % [amount, str(kind_def(gd, str(rec.get("kind", ""))).get("name_en", rec.get("kind", ""))), int(rec["pool_lt"]), target_cost]],
	}


## Evaluates Phase-2 Player Own Ground commissioning eligibility (`great-projects.md` Rule 12, `AC-GP-19`):
## either (a) self-built/claimed Cave Abode Grade >= 4 AND active stacked density >= 1.5, OR (b) founded minor sect seat.
static func check_own_ground_eligibility(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place: Dictionary,
		sheet: StatSheet = null) -> Dictionary:
	var c: Dictionary = constants(gd)
	var min_grade: int = int(c.get("abode_min_grade", 4))
	var min_density: float = float(c.get("abode_min_density", 1.5))
	if gd == null or db == null or player == null or place.is_empty():
		return {"ok": false, "reason": "abode_requirements_not_met", "is_sect_seat": false, "grade": 0, "min_grade": min_grade, "density": 0.0, "min_density": min_density}
	var pid: String = str(place.get("id", ""))
	# Path B: Founded minor sect seat held/led by the player.
	if player.sect_id != "" and str(place.get("sect_id", "")) == player.sect_id:
		var sect: Dictionary = db.peek_record("sects", player.sect_id)
		if not sect.is_empty() and str(sect.get("status", "active")) == "active" \
				and str(sect.get("hq_place_id", "")) == pid \
				and (str(sect.get("leader_id", "")) == player.id or player.sect_rank == "tong_chu"):
			return {"ok": true, "reason": "", "is_sect_seat": true, "grade": 0, "min_grade": min_grade, "density": float(place.get("density", 0.0)), "min_density": min_density}
	# Path A: Pre-sect Cave Abode Grade >= 4 + active stacked density >= 1.5.
	var qi_v: Variant = place.get("qi", null)
	var qi: Dictionary = qi_v as Dictionary if qi_v is Dictionary else {}
	var ab_rec: Dictionary = CaveAbode.home_rec(qi, player.id)
	var is_ab: bool = CaveAbode.is_abode(ab_rec)
	var g: int = CaveAbode.grade_of(ab_rec) if is_ab else 0
	var l1u: float = sheet.total("home_array_density") if sheet != null else 0.0
	var pow_pct: float = sheet.total("formation_power_pct") if sheet != null else 0.0
	var stacked_d: float = float(LandQi.stacked_density(gd, player, qi, float(place.get("density", 0.0)), 0.0, l1u, pow_pct, db, pid).total)
	if is_ab and g >= min_grade and stacked_d + 1e-9 >= min_density:
		return {"ok": true, "reason": "", "is_sect_seat": false, "grade": g, "min_grade": min_grade, "density": stacked_d, "min_density": min_density}
	return {"ok": false, "reason": "abode_requirements_not_met", "is_sect_seat": false, "grade": g, "min_grade": min_grade, "density": stacked_d, "min_density": min_density}


## Opens a `"stage"`, `"refinement"`, or `"repair"` funding order at [param place_id]
## (canonical 3-arg contract per UX B1: `(place_id, work_mode, kind = "")`).
static func start_work_order(
		gd: GameData,
		db: WorldDB,
		player: Character,
		place_id: String,
		work_mode: String,
		kind: String = "",
		year: int = 0,
		season_i: int = 0,
		sheet: StatSheet = null) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	if work_mode != MODE_STAGE and work_mode != MODE_REFINEMENT and work_mode != MODE_REPAIR:
		return {"ok": false, "reason": "invalid_work_mode", "lines": ["Invalid work mode '%s'." % work_mode]}
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Unknown place '%s'." % place_id]}
	var prov: Dictionary = _resolve_province(db, place, null)
	var vid: String = str(prov.get("id", place.get("province_id", "")))
	if vid != "" and has_active_work_in_province(db, vid, place_id):
		return {"ok": false, "reason": "province_project_busy", "lines": ["Another Great Project is already underway in this province."]}

	var rec: Dictionary = place_record(db, place_id)
	if not rec.is_empty() and str(rec.get("work_phase", PHASE_IDLE)) != PHASE_IDLE:
		return {"ok": false, "reason": "project_already_active", "lines": ["This monument already has an active work order."]}

	var holder: String = gp_holder(db, place, prov, rec)
	var hkind: String = holder_kind(holder)
	if hkind == "player":
		if holder != "player:" + player.id:
			return {"ok": false, "reason": "not_owner", "lines": ["This monument belongs to another cultivator's estate."]}
		if player.location_id != place_id:
			return {"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to direct your monument."]}
	elif hkind == "sect":
		var sect: Dictionary = db.peek_record("sects", holder)
		var st_now: float = _player_standing(db, holder, player)
		var hostile_thr: float = float(constants(gd).get("hostile_threshold", -30))
		if st_now <= hostile_thr or _is_player_at_war_with(db, player, sect):
			return {"ok": false, "reason": "hostile_or_war", "lines": ["Hostile or at war with the holding sect."]}
		var is_elder_plus: bool = (player.sect_id == holder) and (player.sect_rank in ["truong_lao", "tong_chu"] or str(sect.get("leader_id", "")) == player.id)
		if not is_elder_plus:
			return {"ok": false, "reason": "not_authorized", "lines": ["Only an Elder or Sect Head of the holding sect may open a monument order."]}

	var free_lvl: int = free_level_for(gd, db, place, prov, rec)
	var founding: bool = false
	if work_mode == MODE_STAGE:
		var is_unbuilt: bool = rec.is_empty() or (int(rec.get("stage", 0)) == 0 and str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_UNBUILT)
		if is_unbuilt:
			# Rule 12 Grade-Drop Parity: founding a new Stage 1 on player own ground requires full Phase-2 requirements.
			if hkind == "player":
				var own_chk: Dictionary = check_own_ground_eligibility(gd, db, player, place, sheet)
				if not bool(own_chk.get("ok", false)):
					return own_chk
			var k_use: String = kind if kind != "" else str(rec.get("kind", ""))
			if k_use == "":
				return {"ok": false, "reason": "missing_kind", "lines": ["Specify a Great Project kind to found Stage 1."]}
			var elig_opts: Dictionary = {"phase2_own_ground": true} if hkind == "player" else {}
			var host_chk: Dictionary = can_host_project(gd, db, place, k_use, true, elig_opts)
			if not bool(host_chk.get("ok", false)):
				return {"ok": false, "reason": str(host_chk.get("reason", "ineligible_kind")), "lines": ["Cannot found '%s' at this place (%s)." % [k_use, str(host_chk.get("reason", ""))]]}
			var tc1: int = stage_cost(gd, k_use, 1, free_lvl)
			if rec.is_empty():
				rec = make_record(place_id, int(place.get("continent_id", -1)), vid, k_use, 0, {
					"standing_state": STANDING_UNBUILT,
					"work_phase": PHASE_FUNDING,
					"work_mode": MODE_STAGE,
					"target_cost": tc1,
					"founder_sect_id": holder if hkind == "sect" else "",
					"owner_player_id": player.id if hkind == "player" else "",
				})
			else:
				rec["kind"] = k_use
				rec["standing_state"] = STANDING_UNBUILT
				rec["work_phase"] = PHASE_FUNDING
				rec["work_mode"] = MODE_STAGE
				rec["target_cost"] = tc1
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
			founding = true
		else:
			var k_cur: String = str(rec.get("kind", ""))
			if kind != "" and kind != k_cur:
				return {"ok": false, "reason": "kind_mismatch", "lines": ["Place already hosts '%s'." % k_cur]}
			if str(rec.get("standing_state", "")) == STANDING_DAMAGED:
				return {"ok": false, "reason": "needs_repair", "lines": ["Repair the damaged monument before advancing stages."]}
			var stg: int = int(rec.get("stage", 0))
			var n_k: int = stage_count(gd, k_cur)
			if stg >= n_k:
				return {"ok": false, "reason": "max_stage_reached", "lines": ["All named stages are complete; open a refinement order instead."]}
			rec["work_phase"] = PHASE_FUNDING
			rec["work_mode"] = MODE_STAGE
			rec["target_cost"] = stage_cost(gd, k_cur, stg + 1, free_lvl)
			rec["pool_lt"] = 0
			rec["player_pledged_stage"] = 0
			rec["seasons_left"] = 0
	elif work_mode == MODE_REFINEMENT:
		if rec.is_empty():
			return {"ok": false, "reason": "no_project", "lines": ["No completed monument here to refine."]}
		var k_ref: String = str(rec.get("kind", ""))
		if kind != "" and kind != k_ref:
			return {"ok": false, "reason": "kind_mismatch", "lines": ["Place hosts '%s', not '%s'." % [k_ref, kind]]}
		var n_k_ref: int = stage_count(gd, k_ref)
		if str(rec.get("standing_state", "")) != STANDING_INTACT or int(rec.get("stage", 0)) < n_k_ref:
			return {"ok": false, "reason": "not_ready_for_refinement", "lines": ["Monument must be complete and intact before refining."]}
		var e_next: int = n_k_ref + int(rec.get("refinement", 0)) + 1
		rec["work_phase"] = PHASE_FUNDING
		rec["work_mode"] = MODE_REFINEMENT
		rec["target_cost"] = stage_cost(gd, k_ref, e_next, free_lvl)
		rec["pool_lt"] = 0
		rec["player_pledged_stage"] = 0
		rec["seasons_left"] = 0
	elif work_mode == MODE_REPAIR:
		if rec.is_empty() or str(rec.get("standing_state", "")) != STANDING_DAMAGED or int(rec.get("damaged_stage", 0)) < 1:
			return {"ok": false, "reason": "not_damaged", "lines": ["This monument does not require repair."]}
		var k_rep: String = str(rec.get("kind", ""))
		if kind != "" and kind != k_rep:
			return {"ok": false, "reason": "kind_mismatch", "lines": ["Place hosts '%s', not '%s'." % [k_rep, kind]]}
		rec["work_phase"] = PHASE_FUNDING
		rec["work_mode"] = MODE_REPAIR
		rec["target_cost"] = repair_cost(gd, k_rep, int(rec.get("damaged_stage", 0)), free_lvl)
		rec["pool_lt"] = 0
		rec["player_pledged_stage"] = 0
		rec["seasons_left"] = 0

	db.put(TABLE, rec)
	if founding:
		_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"work_mode": work_mode,
		"kind": str(rec.get("kind", "")),
		"target_cost": int(rec.get("target_cost", 0)),
		"free_level": free_lvl,
		"lines": ["Opened %s funding pool for %s (%d linh thạch)." % [work_mode, str(kind_def(gd, str(rec.get("kind", ""))).get("name_en", rec.get("kind", ""))), int(rec.get("target_cost", 0))]],
	}


## Commissions Stage 1 of [param project_kind] on the player's own ground (Phase 2: Grade >= 4 + active stacked
## density >= 1.5 OR founded minor sect seat; Rule 12, `AC-GP-19`). Enforces `Away` lock (`location_id == home_id`).
static func commission_own_ground(
		gd: GameData,
		db: WorldDB,
		player: Character,
		project_kind: String,
		year: int = 0,
		season_i: int = 0,
		sheet: StatSheet = null) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	if player.home_id == "":
		return {"ok": false, "reason": "abode_requirements_not_met", "lines": ["You have no Cave Abode or founded sect seat."]}
	if player.location_id != player.home_id:
		return {"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to commission a Great Project."]}
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Home place not found."]}
	var elig_own: Dictionary = check_own_ground_eligibility(gd, db, player, home, sheet)
	if not bool(elig_own.get("ok", false)):
		return {
			"ok": false,
			"reason": "abode_requirements_not_met",
			"grade": int(elig_own.get("grade", 0)),
			"min_grade": int(elig_own.get("min_grade", 4)),
			"density": float(elig_own.get("density", 0.0)),
			"min_density": float(elig_own.get("min_density", 1.5)),
			"lines": ["Requires Cave Abode Grade >= %d and active stacked density >= %.1f, or a founded minor sect seat." % [int(elig_own.get("min_grade", 4)), float(elig_own.get("min_density", 1.5))]],
		}
	var host_chk: Dictionary = can_host_project(gd, db, home, project_kind, true, {"phase2_own_ground": true})
	if not bool(host_chk.get("ok", false)):
		return {"ok": false, "reason": str(host_chk.get("reason", "ineligible_kind")), "lines": ["Cannot commission '%s' here (%s)." % [project_kind, str(host_chk.get("reason", ""))]]}

	var prov: Dictionary = _resolve_province(db, home, null)
	var vid: String = str(prov.get("id", home.get("province_id", "")))
	var is_sect_seat: bool = bool(elig_own.get("is_sect_seat", false))
	var existing: Dictionary = place_record(db, player.home_id)
	var rec: Dictionary
	if existing.is_empty():
		rec = make_record(player.home_id, int(home.get("continent_id", -1)), vid, project_kind, 0, {
			"standing_state": STANDING_UNBUILT,
			"work_phase": PHASE_FUNDING,
			"work_mode": MODE_STAGE,
			"owner_player_id": "" if is_sect_seat else player.id,
			"founder_sect_id": player.sect_id if is_sect_seat else "",
		})
	else:
		rec = existing
		rec["kind"] = project_kind
		rec["standing_state"] = STANDING_UNBUILT
		rec["work_phase"] = PHASE_FUNDING
		rec["work_mode"] = MODE_STAGE
		rec["pool_lt"] = 0
		rec["player_pledged_stage"] = 0
		rec["seasons_left"] = 0
		rec["owner_player_id"] = "" if is_sect_seat else player.id
		if is_sect_seat:
			rec["founder_sect_id"] = player.sect_id

	var free_lvl: int = free_level_for(gd, db, home, prov, rec)
	rec["target_cost"] = stage_cost(gd, project_kind, 1, free_lvl)
	db.put(TABLE, rec)
	_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
	return {
		"ok": true,
		"reason": "",
		"place_id": player.home_id,
		"kind": project_kind,
		"holder_id": gp_holder(db, home, prov, rec),
		"target_cost": int(rec["target_cost"]),
		"free_level": free_lvl,
		"lines": ["Commissioned %s on your own ground (%d linh thạch, free level %d)." % [str(kind_def(gd, project_kind).get("name_en", project_kind)), int(rec["target_cost"]), free_lvl]],
	}


# --- Formula F5: Four-Gate Access Check & Continuous Auto-Pause ---------------------------

## Formula F5: evaluates the 4 ordered active-perk access gates at [param place_or_id] for [param player]
## (`AC-GP-13`, `AC-GP-14`). Never mutates balances; caller charges via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`.
static func access_check(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "fee": 0, "reason": "missing_place", "access_tier": "none", "holder_id": "", "holder_kind": "unheld", "open_dial": 0, "standing": 0.0, "cadence": ""}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = place_record(db, pid)
	if rec.is_empty():
		return {"ok": false, "fee": 0, "reason": "no_project", "access_tier": "none", "holder_id": "", "holder_kind": "unheld", "open_dial": 0, "standing": 0.0, "cadence": ""}
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = kind_def(gd, kind)
	var cadence: String = str(kd.get("access_cadence", ""))
	var prov: Dictionary = _resolve_province(db, place, null)
	var holder: String = gp_holder(db, place, prov, rec)
	var hkind: String = holder_kind(holder)

	var ss: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var n_k: int = stage_count(gd, kind)
	if ss == STANDING_UNPAID:
		return {"ok": false, "fee": 0, "reason": "monument_unpaid", "access_tier": "paused", "holder_id": holder, "holder_kind": hkind, "open_dial": 0, "standing": 0.0, "cadence": cadence}
	if ss == STANDING_DAMAGED or effective_stage(rec) < n_k or n_k <= 0:
		return {"ok": false, "fee": 0, "reason": "monument_incomplete", "access_tier": "locked", "holder_id": holder, "holder_kind": hkind, "open_dial": 0, "standing": 0.0, "cadence": cadence}

	# Gate 1: Unheld site (`""`, e.g., wild Sanctuary Place 181) or player's own ground -> Free (0 LT).
	if holder == "":
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "unheld", "holder_id": "", "holder_kind": "unheld", "open_dial": 4, "standing": 0.0, "cadence": cadence}
	if hkind == "player":
		var is_owner: bool = player != null and holder == "player:" + player.id
		return {"ok": is_owner, "fee": 0, "reason": "" if is_owner else "not_owner", "access_tier": "own_ground" if is_owner else "refused", "holder_id": holder, "holder_kind": "player", "open_dial": 4, "standing": 0.0, "cadence": cadence}

	var sect: Dictionary = db.peek_record("sects", holder) if db != null else {}
	var o_dial: int = int(Dictionary(sect.get("dials", {})).get("openness", 2))
	var st: float = _player_standing(db, holder, player)
	var c: Dictionary = constants(gd)
	var hostile_thr: float = float(c.get("hostile_threshold", -30))

	# Gate 2: Hostile (`St <= -30`) or at war -> Refused (overrides Patron!).
	if st <= hostile_thr or _is_player_at_war_with(db, player, sect):
		return {"ok": false, "fee": 0, "reason": "hostile_or_war", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}

	# Gate 3: Member of holder (or its overlord great sect) OR latched Patron -> Free (bypasses O == 0!).
	if player != null and player.sect_id != "":
		if player.sect_id == holder or (str(sect.get("lord_id", "")) != "" and player.sect_id == str(sect.get("lord_id", ""))):
			return {"ok": true, "fee": 0, "reason": "", "access_tier": "member", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}
	if player != null and bool(Dictionary(rec.get("patron_ids", {})).get(player.id, false)):
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "patron", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}

	# Gate 4: Outsider (Openness + Standing).
	if o_dial <= 0:
		return {"ok": false, "fee": 0, "reason": "sect_closed", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}
	var honored_st: float = float(c.get("honored_standing", 75))
	if st >= honored_st:
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "honored", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}

	var fee_base: int = int(kd.get("fee_base", 0))
	if fee_base <= 0:
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "passive", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_idx: int = clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)
	var r_scale: float = float(r_scales[r_idx])
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var friendly_st: float = float(c.get("friendly_standing", 40))
	var st_disc: float = float(c.get("standing_discount_friendly", 0.5))
	var st_slope: float = float(c.get("standing_slope", 0.002))
	var st_mult: float = st_disc if st >= friendly_st else (1.0 - st_slope * st)
	var fee: int = maxi(1, round_half_up(float(fee_base) * r_scale * o_mult * st_mult))
	return {"ok": true, "fee": fee, "reason": "", "access_tier": "outsider", "holder_id": holder, "holder_kind": "sect", "open_dial": o_dial, "standing": st, "cadence": cadence}


## Toggles an opt-in continuous active-perk access pass for [param player] at [param place_id].
## Charges conserved `great_project_fee` transfer when activating an outsider pass for the current season.
static func toggle_player_access(gd: GameData, db: WorldDB, player: Character, place_id: String, enabled: bool, s_idx: int) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "enabled": false, "fee": 0, "lines": ["No active world."]}
	if not enabled:
		player.gp_access_toggles.erase(place_id)
		return {"ok": true, "reason": "", "place_id": place_id, "enabled": false, "fee": 0, "access_tier": "", "lines": ["Great Project access pass paused."]}

	var chk: Dictionary = access_check(gd, db, player, place_id)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"reason": str(chk.get("reason", "refused")),
			"place_id": place_id,
			"enabled": false,
			"fee": 0,
			"access_tier": str(chk.get("access_tier", "refused")),
			"lines": ["Access refused (%s)." % str(chk.get("reason", ""))],
		}
	var rec: Dictionary = place_record(db, place_id)
	var kind: String = str(rec.get("kind", ""))
	if not _player_present_for_access(player, place_id, kind):
		return {"ok": false, "reason": "away", "place_id": place_id, "enabled": false, "fee": 0, "access_tier": str(chk.get("access_tier", "")), "lines": ["You must be at this place (or homed here for abode perks) to enable access."]}

	var fee: int = int(chk.get("fee", 0))
	var already_paid: bool = player.gp_access_toggles.has(place_id) and int(player.gp_access_toggles[place_id]) == s_idx
	var charged: int = 0
	if fee > 0 and not already_paid:
		if player.linh_thach < fee:
			return {"ok": false, "reason": "insufficient_stones", "place_id": place_id, "enabled": false, "fee": fee, "access_tier": str(chk.get("access_tier", "")), "lines": ["Access requires %d linh thạch; you have %d." % [fee, player.linh_thach]]}
		charged = MoneyLedger.player_pay(db, player, "sect:" + str(chk.get("holder_id", "")), fee, "great_project_fee")
		if charged < fee:
			return {"ok": false, "reason": "insufficient_stones", "place_id": place_id, "enabled": false, "fee": fee, "access_tier": str(chk.get("access_tier", "")), "lines": ["Access fee payment failed."]}
	player.gp_access_toggles[place_id] = s_idx
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"enabled": true,
		"fee": charged,
		"access_tier": str(chk.get("access_tier", "")),
		"lines": ["Great Project access enabled%s." % (" (%d linh thạch)" % charged if charged > 0 else " (free)")],
	}


## Processes seasonal/yearly renewal & zero-debt auto-pause for all active continuous access toggles on [param player]
## (`great-projects.md` Rule 9, `AC-GP-13`). Returns non-blocking status notice strings.
static func bill_player_access_toggles(gd: GameData, db: WorldDB, player: Character, s_idx: int, year_rolled: bool) -> Array:
	var notices: Array = []
	if gd == null or db == null or player == null or player.gp_access_toggles.is_empty():
		return notices
	var pids: Array = player.gp_access_toggles.keys()
	pids.sort()
	for raw_pid in pids:
		var pid: String = str(raw_pid)
		var rec: Dictionary = place_record(db, pid)
		var kind: String = str(rec.get("kind", ""))
		if rec.is_empty() or kind == "":
			player.gp_access_toggles.erase(pid)
			continue
		if not _player_present_for_access(player, pid, kind):
			player.gp_access_toggles.erase(pid)
			notices.append("  Great Project access at %s paused: you left the site." % str(db.peek_record("places", pid).get("name", pid)))
			continue
		var chk: Dictionary = access_check(gd, db, player, pid)
		if not bool(chk.get("ok", false)):
			player.gp_access_toggles.erase(pid)
			notices.append("  Great Project access at %s paused (%s)." % [str(db.peek_record("places", pid).get("name", pid)), str(chk.get("reason", ""))])
			continue
		var cadence: String = str(chk.get("cadence", ""))
		if cadence == "yearly_array" and not year_rolled:
			continue
		var last_paid: int = int(player.gp_access_toggles.get(pid, -999))
		if last_paid == s_idx:
			continue
		var fee: int = int(chk.get("fee", 0))
		if fee > 0:
			if player.linh_thach < fee:
				player.gp_access_toggles.erase(pid)
				notices.append("  Great Project access at %s paused: insufficient linh thạch (%d needed; zero debt)." % [str(db.peek_record("places", pid).get("name", pid)), fee])
				continue
			MoneyLedger.player_pay(db, player, "sect:" + str(chk.get("holder_id", "")), fee, "great_project_fee")
		player.gp_access_toggles[pid] = s_idx
	return notices


## Bills Phase-2 Player Own Ground Upkept monuments each season (`great-projects.md` Rule 12, F2).
## Applies Earth purity `tho_cut`, burns via `MoneyLedger.player_pay(..., "", up, "burn_great_project")`,
## and sets `pending_upkeep` (`1` paid / `-1` missed) for S6.
static func bill_player_own_ground_upkeep(gd: GameData, db: WorldDB, player: Character) -> Array:
	var notices: Array = []
	if gd == null or db == null or player == null or db.count(TABLE) == 0:
		return notices
	var tho: float = player.linh_can.purity("tho") if player.linh_can != null else 0.0
	for rec_v in sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("owner_player_id", "")) != player.id:
			continue
		var stg: int = int(rec.get("stage", 0))
		var kind: String = str(rec.get("kind", ""))
		if stg <= 0 or not is_upkept(gd, kind):
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty():
			continue
		var prov: Dictionary = _resolve_province(db, place, null)
		if gp_holder(db, place, prov, rec) != "player:" + player.id:
			continue
		if player.home_id != pid:
			# Moved home: stop billing player; S6 marks unpaid & decays unless hidden.
			if not bool(place.get("hidden", false)):
				rec["pending_upkeep"] = -1
			continue
		var up: int = upkeep_player_ground(gd, kind, stg, int(rec.get("refinement", 0)), tho)
		if up <= 0:
			rec["pending_upkeep"] = 1
			continue
		if player.linh_thach >= up:
			MoneyLedger.player_pay(db, player, "", up, "burn_great_project")
			rec["pending_upkeep"] = 1
		else:
			rec["pending_upkeep"] = -1
			notices.append("  Your %s upkeep (%d linh thạch) went unpaid." % [str(kind_def(gd, kind).get("name_en", kind)), up])
	return notices


## Called when the player leaves [param old_home_id] (`open_abode`, `claim_abode`, `take_residence`; Rule 12).
static func on_player_leave_home(gd: GameData, db: WorldDB, player: Character, old_home_id: String) -> void:
	if db == null or player == null or old_home_id == "":
		return
	player.gp_access_toggles.erase(old_home_id)
	var rec: Dictionary = place_record(db, old_home_id)
	if rec.is_empty():
		return
	if str(rec.get("owner_player_id", "")) == player.id and int(rec.get("stage", 0)) >= 1 and is_upkept(gd, str(rec.get("kind", ""))):
		var place: Dictionary = db.peek_record("places", old_home_id)
		if not bool(place.get("hidden", false)):
			rec["pending_upkeep"] = -1


## Called on player death (`_end_life`; Rule 12): Permanent stages remain intact on the land, while
## Upkept own-ground stages stop billing and enter the unpaid decay track unless hidden.
static func on_player_death(gd: GameData, db: WorldDB, player_id: String, home_id: String) -> void:
	if db == null or player_id == "" or home_id == "":
		return
	var rec: Dictionary = place_record(db, home_id)
	if rec.is_empty():
		return
	if str(rec.get("owner_player_id", "")) == player_id and int(rec.get("stage", 0)) >= 1 and is_upkept(gd, str(rec.get("kind", ""))):
		var place: Dictionary = db.peek_record("places", home_id)
		if not bool(place.get("hidden", false)):
			rec["pending_upkeep"] = -1


static func _player_present_for_access(player: Character, place_id: String, kind: String) -> bool:
	if player == null:
		return false
	if kind == "tu_linh_dai_tran" or kind == "linh_dien":
		return player.home_id == place_id or (player.home_id == "" and player.location_id == place_id)
	return player.location_id == place_id


# --- Formula F6: Setbacks, Repair, Conquest & Sparse S6 Progression Tick ------------------

## Returns the strongest (`min`) setback mitigation multiplier from completed intact `ho_thanh_dai_tran`
## monuments in [param province_id], or `1.0` if none exist.
static func ward_factor_in_province(gd: GameData, db: WorldDB, province_id: String) -> float:
	if gd == null or db == null or province_id == "" or db.count(TABLE) == 0:
		return 1.0
	var n_ward: int = stage_count(gd, "ho_thanh_dai_tran")
	if n_ward <= 0:
		return 1.0
	var c_setback: float = float(Dictionary(kind_def(gd, "ho_thanh_dai_tran").get("perk", {})).get("setback_c", 0.50))
	var best: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != province_id:
			continue
		if str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		if str(rec.get("standing_state", "")) != STANDING_INTACT or int(rec.get("stage", 0)) < n_ward:
			continue
		var r_ward: int = maxi(0, int(rec.get("refinement", 0)))
		var f: float = 1.0 / (1.0 + c_setback * float(1 + r_ward))
		if f < best:
			best = f
	return best


## Returns the total effective level of ordinary `warding_wall` buildings in [param province].
static func wall_level_in_province(gd: GameData, province: Dictionary) -> int:
	if gd == null or province.is_empty():
		return 0
	var walls: int = 0
	var bv: Variant = province.get("buildings", null)
	if bv is Array:
		for b_v in bv as Array:
			if b_v is Dictionary and str((b_v as Dictionary).get("kind", "")) == "warding_wall":
				walls += ProvinceBuildings.effective(gd, b_v as Dictionary)
	return walls


## Formula F6: war / beast-tide setback probability `p_base[cause] * 1/(1 + 0.20 * wall_lvl) * gp_ward_factor` (`AC-GP-17`).
static func setback_prob(gd: GameData, cause: String, wall_lvl: int, gp_ward_factor: float = 1.0) -> float:
	if gd == null:
		return 0.0
	var c: Dictionary = constants(gd)
	var p_base: float = float(Dictionary(c.get("p_base", {})).get(cause, 0.0))
	if p_base <= 0.0:
		return 0.0
	var wall_k: float = float(c.get("wall_setback_k", 0.20))
	var wall_mult: float = 1.0 / (1.0 + wall_k * float(maxi(0, wall_lvl)))
	return clampf(p_base * wall_mult * clampf(gp_ward_factor, 0.0, 1.0), 0.0, 1.0)


## Formula F6: repair cost `repair_frac * stage_cost(k, damaged_stage, free_lvl)` pre-clamped at `cost_int_guard` (`AC-GP-17`).
static func repair_cost(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> int:
	if gd == null or damaged_stage <= 0:
		return 0
	var rf: float = float(constants(gd).get("repair_frac", 0.5))
	var sc: float = float(stage_cost(gd, k, damaged_stage, free_lvl))
	return _clamp_cost_int(rf * sc, cost_int_guard(gd))


## Formula F6: repair duration `max(1, ceil(build_seasons(k, damaged_stage) / 2))` (`AC-GP-17`).
static func repair_seasons(gd: GameData, k: String, damaged_stage: int) -> int:
	if gd == null or damaged_stage <= 0:
		return 1
	var bs: int = build_seasons(gd, k, damaged_stage)
	return maxi(1, int(ceil(float(bs) * 0.5)))


## Deterministic keyed setback roll (`ADR-0002` Rule 4, `TR-sim-002`: zero-draw on degenerate `p <= 0` or `p >= 1`).
## Supply [param roll_override] `>= 0.0` in tests to inject a deterministic uniform draw in `[0, 1)`.
static func roll_setback(
		gd: GameData,
		db: WorldDB,
		rec: Dictionary,
		cause: String,
		year: int,
		season_i: int,
		roll_override: float = -1.0) -> bool:
	if gd == null or db == null or rec.is_empty():
		return false
	var vid: String = str(rec.get("province_id", ""))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, vid) if vid != "" else {}
	var wall_lvl: int = wall_level_in_province(gd, prov)
	var ward_f: float = ward_factor_in_province(gd, db, vid)
	var p: float = setback_prob(gd, cause, wall_lvl, ward_f)
	if p <= 0.0:
		return false
	var hit: bool = false
	if roll_override >= 0.0:
		hit = roll_override < p
	elif p >= 1.0:
		hit = true
	else:
		var seed_s: String = str(db.peek_record("world", "w_meta").get("seed", ""))
		var cid: int = int(rec.get("continent_id", -1))
		var abs_s: int = MapChange.abs_season(year, season_i)
		var rng := RandomNumberGenerator.new()
		rng.seed = RngUtils.stable_hash("gp_setback:%s:%s:%d:%d:%s" % [seed_s, vid, cid, abs_s, cause])
		hit = rng.randf() < p
	if hit:
		return apply_setback(gd, db, rec, cause, year, season_i)
	return false


## Applies Rule 10 Step A & Step B setback transitions (`AC-GP-17`, `AC-GP-27`), handling single & double
## setbacks on `"damaged"` Permanent monuments and retargeting/cancelling concurrent work orders cleanly.
static func apply_setback(gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int = 0, season_i: int = 0) -> bool:
	if gd == null or db == null or rec.is_empty():
		return false
	var stage: int = int(rec.get("stage", 0))
	var wp: String = str(rec.get("work_phase", PHASE_IDLE))
	if stage <= 0 and wp == PHASE_IDLE:
		return false
	var kind: String = str(rec.get("kind", ""))
	var upkept: bool = is_upkept(gd, kind)
	var refinement: int = int(rec.get("refinement", 0))
	var ss: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var standing_altered: bool = false

	# Step A — Standing monument (stage >= 1)
	if stage >= 1:
		if refinement > 0:
			rec["refinement"] = refinement - 1
			standing_altered = true
		elif upkept:
			var next_s_u: int = stage - 1
			rec["stage"] = next_s_u
			standing_altered = true
			if next_s_u <= 0:
				rec["stage"] = 0
				rec["standing_state"] = STANDING_UNBUILT
				rec["unpaid_seasons"] = 0
				rec["damaged_stage"] = 0
		else:
			if ss == STANDING_DAMAGED:
				# Double setback on already-Damaged Permanent monument (`AC-GP-27`)
				var next_s_p: int = stage - 1
				standing_altered = true
				if next_s_p >= 1:
					rec["stage"] = next_s_p
					rec["damaged_stage"] = next_s_p
					rec["standing_state"] = STANDING_DAMAGED
				else:
					rec["stage"] = 0
					rec["damaged_stage"] = 0
					rec["standing_state"] = STANDING_UNBUILT
			else:
				rec["standing_state"] = STANDING_DAMAGED
				rec["damaged_stage"] = stage
				standing_altered = true

	# Step B — Concurrent in-progress work (`work_phase != "idle"`)
	if wp != PHASE_IDLE:
		var p_pledged: int = int(rec.get("player_pledged_stage", 0))
		if p_pledged <= 0:
			rec["work_phase"] = PHASE_IDLE
			rec["work_mode"] = MODE_NONE
			rec["target_cost"] = 0
			rec["pool_lt"] = 0
			rec["player_pledged_stage"] = 0
			rec["seasons_left"] = 0
			rec.erase("pending_npc_alloc")
			if int(rec["stage"]) == 0:
				rec["kind"] = ""
		else:
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			var place: Dictionary = db.peek_record("places", pid)
			var prov: Dictionary = _resolve_province(db, place, null)
			var free_lvl: int = free_level_for(gd, db, place, prov, rec)
			if int(rec["stage"]) == 0:
				if not standing_altered:
					if wp == PHASE_BUILDING:
						rec["seasons_left"] = int(rec.get("seasons_left", 0)) + 1
				else:
					var tc0: int = stage_cost(gd, kind, 1, free_lvl)
					rec["work_mode"] = MODE_STAGE
					rec["target_cost"] = tc0
					rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), tc0)
					if tc0 > 0 and int(rec["pool_lt"]) >= tc0:
						rec["work_phase"] = PHASE_BUILDING
						rec["seasons_left"] = build_seasons(gd, kind, 1)
					else:
						rec["work_phase"] = PHASE_FUNDING
						rec["seasons_left"] = 0
			elif standing_altered:
				if str(rec["standing_state"]) == STANDING_DAMAGED:
					var d_stg: int = int(rec.get("damaged_stage", int(rec["stage"])))
					var rc: int = repair_cost(gd, kind, d_stg, free_lvl)
					rec["work_mode"] = MODE_REPAIR
					rec["target_cost"] = rc
					rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), rc)
					if (rc > 0 and int(rec["pool_lt"]) >= rc) or wp == PHASE_BUILDING:
						rec["work_phase"] = PHASE_BUILDING
						rec["seasons_left"] = repair_seasons(gd, kind, d_stg)
					else:
						rec["work_phase"] = PHASE_FUNDING
						rec["seasons_left"] = 0
				else:
					var n_k: int = stage_count(gd, kind)
					var cur_s: int = int(rec["stage"])
					var cur_r: int = int(rec["refinement"])
					var target_e: int = (n_k + cur_r + 1) if cur_s >= n_k else (cur_s + 1)
					rec["work_mode"] = MODE_REFINEMENT if cur_s >= n_k else MODE_STAGE
					var tc_new: int = stage_cost(gd, kind, target_e, free_lvl)
					rec["target_cost"] = tc_new
					rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), tc_new)
					if tc_new > 0 and int(rec["pool_lt"]) >= tc_new:
						rec["work_phase"] = PHASE_BUILDING
						rec["seasons_left"] = build_seasons(gd, kind, target_e)
					else:
						rec["work_phase"] = PHASE_FUNDING
						rec["seasons_left"] = 0

	db.put(TABLE, rec)
	_notify_province_changed(gd, db, rec)
	_emit_chronicle_event(gd, db, rec, "great_project_setback", year, season_i, true, {"cause": cause})
	return true


## Queues a province shock (`"beast_tide"`, `"conquest"`, `"war_raid"`) to be evaluated sparsely in S6 step 5.
static func enqueue_shock(db: WorldDB, province_id: String, cause: String) -> void:
	if db == null or province_id == "" or cause == "" or db.count(TABLE) == 0:
		return
	var db_id: int = db.get_instance_id()
	var list_v: Variant = _pending_shocks.get(db_id, null)
	var list: Array
	if list_v is Array:
		list = list_v as Array
	else:
		list = []
		_pending_shocks[db_id] = list
	list.append({"province_id": province_id, "cause": cause})


## Rule 11 Conquest & Territory Transfer handler (`AC-GP-18`):
## Completed stages, refinements, and latched `patron_ids` stay with the land; in-progress work orders
## with `player_pledged_stage > 0` survive intact for the new holder, while pure-NPC orders (`== 0`)
## cancel cleanly (`pool_lt = 0`, zero refunded minting). When [param is_conquest] is true, enqueues
## `"conquest"` setback shocks for affected provinces. Returns affected `place_id`s.
static func on_holder_changed(
		gd: GameData,
		db: WorldDB,
		target_id: String,
		old_holder: String,
		new_holder: String,
		is_conquest: bool = false,
		year: int = 0,
		season_i: int = 0) -> Array:
	var affected: Array = []
	if db == null or target_id == "" or db.count(TABLE) == 0:
		return affected
	var tname: String = db.table_of(target_id)
	var place_set: Dictionary = {}
	if tname == "places":
		place_set[target_id] = true
	elif tname == "regions":
		var reg: Dictionary = db.peek_record("regions", target_id)
		for raw_pid in Array(reg.get("places", [])):
			place_set[str(raw_pid)] = true
	elif tname == Provinces.TABLE:
		var prov: Dictionary = db.peek_record(Provinces.TABLE, target_id)
		for raw_pid in Array(prov.get("places", [])):
			place_set[str(raw_pid)] = true
	if place_set.is_empty():
		return affected

	var shocked_provs: Dictionary = {}
	var any_changed: bool = false
	for rec_v in sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if not place_set.has(pid):
			continue
		affected.append(pid)
		var wp: String = str(rec.get("work_phase", PHASE_IDLE))
		if wp != PHASE_IDLE and int(rec.get("player_pledged_stage", 0)) == 0:
			# Purely old-sect-funded work cancels cleanly with zero refund (already burned at contribution time).
			rec["work_phase"] = PHASE_IDLE
			rec["work_mode"] = MODE_NONE
			rec["target_cost"] = 0
			rec["pool_lt"] = 0
			rec["player_pledged_stage"] = 0
			rec["seasons_left"] = 0
			rec.erase("pending_npc_alloc")
			if int(rec.get("stage", 0)) == 0:
				rec["kind"] = ""
			any_changed = true
		else:
			# Drop any queued old-holder NPC allocation so old sect doesn't fund post-conquest; keep pool_lt intact!
			if rec.has("pending_npc_alloc"):
				rec.erase("pending_npc_alloc")
		var vid: String = str(rec.get("province_id", ""))
		if is_conquest and vid != "" and not shocked_provs.has(vid):
			shocked_provs[vid] = true
			enqueue_shock(db, vid, "conquest")
		if gd != null:
			_notify_province_changed(gd, db, rec)
	if any_changed or not affected.is_empty():
		ProvinceBuildings.invalidate_bills(db)
	return affected


## Sparse S6 progression step (`great-projects.md` Rule 8, `ADR-0008` D4, `ADR-0014`):
## Iterates ONLY over `db.table("great_projects")` sorted by ascending numeric `continent_id`, executing:
## (1) last season's paid/unpaid upkeep flags, (2) `unpaid_seasons` decay at `ruin_seasons`,
## (3) queued `pending_npc_alloc` pool deposits, (4) `seasons_left` countdown & completion,
## (5) deterministic keyed war/beast-tide setbacks.
static func season_step(gd: GameData, db: WorldDB, year: int, season_i: int) -> Dictionary:
	var stats := {"processed": 0, "completed": 0, "decayed": 0, "setbacks": 0}
	if gd == null or db == null:
		return stats
	var db_id: int = db.get_instance_id()
	var queued_shocks: Array = []
	if _pending_shocks.has(db_id):
		queued_shocks = _pending_shocks[db_id] as Array
		_pending_shocks.erase(db_id)
	if db.count(TABLE) == 0:
		return stats

	var recs: Array = sorted_records(db)
	var ruin_n: int = int(constants(gd).get("ruin_seasons", 4))

	# Sub-steps 1 & 2: Apply paid/unpaid upkeep flags and decay at ruin_seasons
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		stats["processed"] = int(stats["processed"]) + 1
		var kind: String = str(rec.get("kind", ""))
		var stg: int = int(rec.get("stage", 0))
		var up_flag: int = int(rec.get("pending_upkeep", 0))
		rec.erase("pending_upkeep")
		if stg <= 0 or not is_upkept(gd, kind):
			continue
		# Detect abandoned/dead Phase-2 player own-ground monument if not explicitly flagged yet.
		if up_flag == 0 and str(rec.get("owner_player_id", "")) != "":
			var pid_ab: String = str(rec.get("place_id", rec.get("id", "")))
			var pl_ab: Dictionary = db.peek_record("places", pid_ab)
			if not pl_ab.is_empty() and str(pl_ab.get("sect_id", "")) == "" and not bool(pl_ab.get("hidden", false)):
				var owner_rec: Dictionary = db.peek_record("people", str(rec["owner_player_id"]))
				if owner_rec.is_empty() or not bool(owner_rec.get("alive", false)) or str(owner_rec.get("home_id", "")) != pid_ab:
					up_flag = -1
		if up_flag > 0:
			var was_unp: bool = str(rec.get("standing_state", "")) == STANDING_UNPAID or int(rec.get("unpaid_seasons", 0)) > 0
			rec["standing_state"] = STANDING_INTACT
			rec["unpaid_seasons"] = 0
			if was_unp:
				_notify_province_changed(gd, db, rec)
		elif up_flag < 0:
			var prev_st: String = str(rec.get("standing_state", ""))
			rec["standing_state"] = STANDING_UNPAID
			rec["unpaid_seasons"] = int(rec.get("unpaid_seasons", 0)) + 1
			if prev_st != STANDING_UNPAID:
				_notify_province_changed(gd, db, rec)
			if int(rec["unpaid_seasons"]) >= ruin_n:
				_apply_unpaid_decay(gd, db, rec, year, season_i)
				stats["decayed"] = int(stats["decayed"]) + 1

	# Sub-step 3: Apply previous season's queued NPC allocations (skipped while standing_state == "unpaid")
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var alloc: int = int(rec.get("pending_npc_alloc", 0))
		rec.erase("pending_npc_alloc")
		if alloc <= 0:
			continue
		if str(rec.get("standing_state", "")) == STANDING_UNPAID or str(rec.get("work_phase", PHASE_IDLE)) != PHASE_FUNDING:
			continue
		var tc: int = int(rec.get("target_cost", 0))
		if tc <= 0:
			continue
		rec["pool_lt"] = mini(tc, int(rec.get("pool_lt", 0)) + alloc)
		if int(rec["pool_lt"]) >= tc:
			rec["work_phase"] = PHASE_BUILDING
			rec["seasons_left"] = _work_seasons_for(gd, rec)

	# Sub-step 4: Decrement seasons_left on work_phase == "building" (paused while standing_state == "unpaid")
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("work_phase", PHASE_IDLE)) != PHASE_BUILDING:
			continue
		if str(rec.get("standing_state", "")) == STANDING_UNPAID:
			continue
		var left: int = int(rec.get("seasons_left", 1)) - 1
		rec["seasons_left"] = maxi(0, left)
		if left <= 0:
			_complete_work(gd, db, rec, year, season_i)
			stats["completed"] = int(stats["completed"]) + 1

	# Sub-step 5: Deterministic keyed War / Beast Tide setbacks (Formula F6)
	var shock_map: Dictionary = {}   # province_id -> Array[String] of unique causes
	for sh_v in queued_shocks:
		if not (sh_v is Dictionary):
			continue
		var sh: Dictionary = sh_v as Dictionary
		var svid: String = str(sh.get("province_id", ""))
		var scause: String = str(sh.get("cause", ""))
		if svid == "" or scause == "":
			continue
		var arr_v: Variant = shock_map.get(svid, null)
		if arr_v == null:
			shock_map[svid] = [scause]
		elif not (arr_v as Array).has(scause):
			(arr_v as Array).append(scause)

	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var causes: Array = []
		if shock_map.has(vid):
			causes = (shock_map[vid] as Array).duplicate()
		if not causes.has("conquest") and not causes.has("war_raid"):
			if _is_contested_war_province(db, vid):
				causes.append("war_raid")
		for c_v in causes:
			if roll_setback(gd, db, rec, str(c_v), year, season_i):
				stats["setbacks"] = int(stats["setbacks"]) + 1
	return stats


static func _apply_unpaid_decay(gd: GameData, db: WorldDB, rec: Dictionary, year: int, season_i: int) -> void:
	rec["unpaid_seasons"] = 0
	var kind: String = str(rec.get("kind", ""))
	var n_k: int = stage_count(gd, kind)
	var cur_r: int = int(rec.get("refinement", 0))
	var cur_s: int = int(rec.get("stage", 0))
	var wp: String = str(rec.get("work_phase", PHASE_IDLE))
	var p_pledged: int = int(rec.get("player_pledged_stage", 0))
	var pid: String = str(rec.get("place_id", rec.get("id", "")))
	var place: Dictionary = db.peek_record("places", pid)
	var prov: Dictionary = _resolve_province(db, place, null)

	if cur_r > 0:
		var new_r: int = cur_r - 1
		rec["refinement"] = new_r
		if wp != PHASE_IDLE:
			if p_pledged <= 0:
				rec["work_phase"] = PHASE_IDLE
				rec["work_mode"] = MODE_NONE
				rec["target_cost"] = 0
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				rec.erase("pending_npc_alloc")
			else:
				var fl: int = free_level_for(gd, db, place, prov, rec)
				var e_next: int = n_k + new_r + 1
				var tc: int = stage_cost(gd, kind, e_next, fl)
				rec["work_mode"] = MODE_REFINEMENT
				rec["target_cost"] = tc
				rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), tc)
				if tc > 0 and int(rec["pool_lt"]) >= tc:
					rec["work_phase"] = PHASE_BUILDING
					rec["seasons_left"] = build_seasons(gd, kind, e_next)
				else:
					rec["work_phase"] = PHASE_FUNDING
					rec["seasons_left"] = 0
	elif cur_s >= 1:
		var new_s: int = cur_s - 1
		rec["stage"] = new_s
		if new_s <= 0:
			rec["stage"] = 0
			rec["standing_state"] = STANDING_UNBUILT
		if wp != PHASE_IDLE:
			if p_pledged <= 0:
				rec["work_phase"] = PHASE_IDLE
				rec["work_mode"] = MODE_NONE
				rec["target_cost"] = 0
				rec["pool_lt"] = 0
				rec["player_pledged_stage"] = 0
				rec["seasons_left"] = 0
				rec.erase("pending_npc_alloc")
				if new_s <= 0:
					rec["kind"] = ""
			else:
				var fl2: int = free_level_for(gd, db, place, prov, rec)
				var e_next2: int = new_s + 1
				var tc2: int = stage_cost(gd, kind, e_next2, fl2)
				rec["work_mode"] = MODE_STAGE
				rec["target_cost"] = tc2
				rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), tc2)
				if tc2 > 0 and int(rec["pool_lt"]) >= tc2:
					rec["work_phase"] = PHASE_BUILDING
					rec["seasons_left"] = build_seasons(gd, kind, e_next2)
				else:
					rec["work_phase"] = PHASE_FUNDING
					rec["seasons_left"] = 0

	_notify_province_changed(gd, db, rec)
	var is_p: bool = _record_has_living_player_patron(db, rec)
	_emit_chronicle_event(gd, db, rec, "great_project_decayed", year, season_i, is_p or int(rec["stage"]) == 0)


static func _complete_work(gd: GameData, db: WorldDB, rec: Dictionary, year: int, season_i: int) -> void:
	var wm: String = str(rec.get("work_mode", MODE_NONE))
	var kind: String = str(rec.get("kind", ""))
	var n_k: int = stage_count(gd, kind)
	var is_p: bool = _record_has_living_player_patron(db, rec)
	var ev_type: String = ""
	var is_news: bool = is_p

	if wm == MODE_STAGE:
		var new_s: int = int(rec.get("stage", 0)) + 1
		rec["stage"] = new_s
		rec["standing_state"] = STANDING_INTACT
		if n_k > 0 and new_s >= n_k:
			rec["completed_year"] = year
			ev_type = "great_project_completed"
			is_news = true
		else:
			ev_type = "great_project_stage"
	elif wm == MODE_REFINEMENT:
		rec["refinement"] = int(rec.get("refinement", 0)) + 1
		ev_type = "great_project_refined"
	elif wm == MODE_REPAIR:
		rec["standing_state"] = STANDING_INTACT
		rec["damaged_stage"] = 0
		ev_type = "great_project_repaired"

	# Clear per-stage work fields ONLY; NEVER wipe latched patron_ids or cumulative pledges_total!
	rec["work_phase"] = PHASE_IDLE
	rec["work_mode"] = MODE_NONE
	rec["target_cost"] = 0
	rec["pool_lt"] = 0
	rec["player_pledged_stage"] = 0
	rec["seasons_left"] = 0
	rec.erase("pending_npc_alloc")

	_notify_province_changed(gd, db, rec)
	if ev_type != "":
		_emit_chronicle_event(gd, db, rec, ev_type, year, season_i, is_news)


static func _work_seasons_for(gd: GameData, rec: Dictionary) -> int:
	var wm: String = str(rec.get("work_mode", MODE_NONE))
	var kind: String = str(rec.get("kind", ""))
	if wm == MODE_REPAIR:
		return repair_seasons(gd, kind, maxi(1, int(rec.get("damaged_stage", 1))))
	var n_k: int = stage_count(gd, kind)
	if wm == MODE_REFINEMENT:
		return build_seasons(gd, kind, n_k + int(rec.get("refinement", 0)) + 1)
	return build_seasons(gd, kind, int(rec.get("stage", 0)) + 1)


static func _notify_province_changed(gd: GameData, db: WorldDB, rec: Dictionary, invalidate_all_bills: bool = false) -> void:
	if db == null or rec.is_empty():
		return
	var vid: String = str(rec.get("province_id", ""))
	var kind: String = str(rec.get("kind", ""))
	var is_hall_gp: bool = (kind == "dan_lo" or kind == "tang_kinh_cac")
	ProvinceBuildings.on_great_project_changed(gd, db, vid, is_hall_gp, invalidate_all_bills)


static func _emit_chronicle_event(
		gd: GameData,
		db: WorldDB,
		rec: Dictionary,
		ev_type: String,
		year: int,
		season_i: int,
		is_news: bool,
		extra_params: Dictionary = {}) -> String:
	if db == null or rec.is_empty():
		return ""
	var pid: String = str(rec.get("place_id", rec.get("id", "")))
	var place: Dictionary = db.peek_record("places", pid)
	var prov: Dictionary = _resolve_province(db, place, null)
	var vid: String = str(rec.get("province_id", prov.get("id", "")))
	var cid: int = int(rec.get("continent_id", -1))
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = kind_def(gd, kind) if gd != null else {}
	var proj_name: String = str(kd.get("name_en", kind))
	var place_name: String = str(place.get("name", pid))
	var holder: String = gp_holder(db, place, prov, rec)
	var hkind: String = holder_kind(holder)
	var holder_name: String = ""
	var people: Array = []
	if hkind == "sect":
		var sect: Dictionary = db.peek_record("sects", holder)
		holder_name = str(sect.get("name", holder))
	elif hkind == "player":
		var opid: String = holder.substr(7)
		holder_name = str(db.peek_record("people", opid).get("name", opid))
		if opid != "":
			people.append(opid)
	var is_patron: bool = _record_has_living_player_patron(db, rec)
	var player_id: String = db.player_id()
	if is_patron and player_id != "" and not people.has(player_id):
		people.append(player_id)
	var n_k: int = stage_count(gd, kind) if gd != null else 0
	var stg: int = int(rec.get("stage", 0))
	var ref_i: int = int(rec.get("refinement", 0))
	var text_key: String = "history." + ev_type
	var text_params := {
		"place_id": pid,
		"place_name": place_name,
		"province_id": vid,
		"continent_id": cid,
		"kind": kind,
		"project_name": proj_name,
		"holder_id": holder,
		"holder_kind": hkind,
		"holder_name": holder_name,
		"stage": stg,
		"max_stages": n_k,
		"refinement": ref_i,
		"is_patron": is_patron,
	}
	for ek in extra_params.keys():
		text_params[ek] = extra_params[ek]
	var fallback_text: String = "%s (%s) at %s [Stage %d/%d]." % [ev_type, proj_name, place_name, stg, n_k]
	var eid: String = db.log_event(year, season_i, ev_type, fallback_text, people, [pid] if pid != "" else [], [], {
		"news": is_news,
		"text_key": text_key,
		"text_params": text_params,
		"place_id": pid,
		"province_id": vid,
		"continent_id": cid,
		"kind": kind,
		"holder_kind": hkind,
	})
	var ev_rec: Dictionary = db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)
	return eid


static func _record_has_living_player_patron(db: WorldDB, rec: Dictionary) -> bool:
	if db == null or rec.is_empty():
		return false
	var pid: String = db.player_id()
	if pid == "":
		return false
	return bool(Dictionary(rec.get("patron_ids", {})).get(pid, false))


static func _player_standing(db: WorldDB, sect_id: String, player: Character) -> float:
	if db == null or sect_id == "" or player == null or player.id == "":
		return 0.0
	var rec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [sect_id, player.id])
	return 0.0 if rec.is_empty() else float(rec.get("standing", 0.0))


static func _is_player_at_war_with(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	if db == null or player == null or player.sect_id == "" or sect.is_empty():
		return false
	var psid: String = player.sect_id
	var hsid: String = str(sect.get("id", ""))
	if psid == hsid:
		return false
	if Array(sect.get("wars", [])).has(psid):
		return true
	if str(Dictionary(sect.get("relation", {})).get(psid, "")) == "war":
		return true
	var psect: Dictionary = db.peek_record("sects", psid)
	if not psect.is_empty():
		if Array(psect.get("wars", [])).has(hsid):
			return true
		if str(Dictionary(psect.get("relation", {})).get(hsid, "")) == "war":
			return true
	return false


static func _is_contested_war_province(db: WorldDB, province_id: String) -> bool:
	if db == null or province_id == "":
		return false
	var prov: Dictionary = db.peek_record(Provinces.TABLE, province_id)
	if prov.is_empty():
		return false
	var my_holder: String = _region_holder(db, str(prov.get("region_id", "")))
	if my_holder == "":
		return false
	var s: Dictionary = db.peek_record("sects", my_holder)
	if s.is_empty():
		return false
	var wars: Array = Array(s.get("wars", []))
	if wars.is_empty():
		return false
	var nbs_v: Variant = prov.get("neighbours", null)
	if not (nbs_v is Array):
		return false
	for raw_nb in nbs_v as Array:
		var nb_vid: String = str((raw_nb as Dictionary).get("province", "")) if raw_nb is Dictionary else str(raw_nb)
		if nb_vid == "":
			continue
		var nb_v: Dictionary = db.peek_record(Provinces.TABLE, nb_vid)
		if nb_v.is_empty():
			continue
		var nb_holder: String = _region_holder(db, str(nb_v.get("region_id", "")))
		if nb_holder != "" and wars.has(nb_holder):
			return true
	return false


# --- Formula F4: Lever Scaling, Multi-Project Aggregation & 10 Signature Perks ------------

const _MOUNTAIN_BIOMES := {
	"high_mountain": true,
	"high mountain": true,
	"mountain": true,
	"mountains": true,
	"karst": true,
	"highland": true,
	"highlands": true,
	"gorge": true,
	"canyon": true,
	"cliff": true,
	"peak": true,
	"alpine": true,
}

const _BASE_ELEMENTS := ["moc", "hoa", "tho", "kim", "thuy"]


## Formula F4: linear-to-logarithmic per-stage & refinement lever `L_eff(per_stage, s, R) = per_stage * (s + ln(1 + R))`.
## Returns `0.0` whenever `s <= 0` or `per_stage <= 0.0`.
static func l_eff(per_stage: float, s: int, r: int = 0) -> float:
	if s <= 0 or per_stage <= 0.0:
		return 0.0
	return per_stage * (float(s) + log(1.0 + float(maxi(0, r))))


## Formula F4: effective scale argument `E = s_eff + ln(1 + R_eff)` for a monument record
## (`0.0` when `"unbuilt"` or `"unpaid"`, `stage - 1` when `"damaged"`, `stage + ln(1 + R)` when `"intact"`).
static func eff_scale_e(gd: GameData, rec: Dictionary) -> float:
	var s_eff: int = effective_stage(rec)
	if s_eff <= 0:
		return 0.0
	var r_eff: int = effective_refinement(gd, rec)
	return float(s_eff) + log(1.0 + float(r_eff))


## Formula F4: hyperbolic reduction multiplier `H_red(x, c) = 1 / (1 + c * x)` strictly in `(0, 1]`.
static func h_red(x: float, c: float) -> float:
	if x <= 0.0 or c <= 0.0:
		return 1.0
	return 1.0 / (1.0 + c * x)


## Formula F4: asymptotic bounded cap bonus `A_cap = M_asym * (c_a * (1 + R)) / (1 + c_a * (1 + R))` strictly in `[0, M_asym)`.
## Returns `0.0` whenever `is_complete` is false.
static func a_cap(is_complete: bool, r: int, m_asym: float, c_a: float = 0.5) -> float:
	if not is_complete or m_asym <= 0.0 or c_a <= 0.0:
		return 0.0
	var z: float = c_a * float(1 + maxi(0, r))
	return m_asym * (z / (1.0 + z))


## Formula F4: divide-the-miss probability/fit lift `D_miss(p, c_m, x) = 1 - (1 - p) / (1 + c_m * x)` strictly in `[0, 1]`.
static func d_miss(p: float, c_m: float, x: float) -> float:
	var p_clamped: float = clampf(p, 0.0, 1.0)
	if x <= 0.0 or c_m <= 0.0:
		return p_clamped
	return clampf(1.0 - (1.0 - p_clamped) / (1.0 + c_m * x), 0.0, 1.0)


## Lightweight O(K) revision signature across all standing Great Projects for cache invalidation
## (ensures tests mutating `db.put("great_projects", ...)` directly are reflected immediately).
static func state_signature(db: WorldDB) -> int:
	if db == null or db.count(TABLE) == 0:
		return 0
	var sig: int = db.count(TABLE) * 1000003
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var st_code: int = 1 if str(rec.get("standing_state", "")) == STANDING_INTACT else (2 if str(rec.get("standing_state", "")) == STANDING_DAMAGED else 0)
		var h: int = (int(rec.get("stage", 0)) * 31 + int(rec.get("refinement", 0)) * 7 + st_code) ^ str(rec.get("place_id", "")).hash()
		sig = (sig * 33 + h) & 0x7fffffff
	return sig


## Evaluates Formula F5 gates for a per-stage active lever (e.g. `dan_lo` seat craft divider at `1 <= s_eff < N_k`),
## allowing `effective_stage >= 1` while still blocking `"unbuilt"`, `"unpaid"`, hostile/war, and `O == 0` outsiders.
static func access_check_lever(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "fee": 0, "reason": "missing_place", "access_tier": "none", "holder_id": "", "holder_kind": "unheld"}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = place_record(db, pid)
	if rec.is_empty():
		return {"ok": false, "fee": 0, "reason": "no_project", "access_tier": "none", "holder_id": "", "holder_kind": "unheld"}
	if is_complete_active(gd, rec):
		return access_check(gd, db, player, place)
	var ss: String = str(rec.get("standing_state", STANDING_UNBUILT))
	if ss == STANDING_UNPAID:
		return {"ok": false, "fee": 0, "reason": "monument_unpaid", "access_tier": "paused", "holder_id": "", "holder_kind": "unheld"}
	if effective_stage(rec) <= 0:
		return {"ok": false, "fee": 0, "reason": "monument_unbuilt", "access_tier": "locked", "holder_id": "", "holder_kind": "unheld"}
	var prov: Dictionary = _resolve_province(db, place, null)
	var holder: String = gp_holder(db, place, prov, rec)
	var hkind: String = holder_kind(holder)
	if holder == "":
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "unheld", "holder_id": "", "holder_kind": "unheld"}
	if hkind == "player":
		var is_owner: bool = player != null and holder == "player:" + player.id
		return {"ok": is_owner, "fee": 0, "reason": "" if is_owner else "not_owner", "access_tier": "own_ground" if is_owner else "refused", "holder_id": holder, "holder_kind": "player"}
	var sect: Dictionary = db.peek_record("sects", holder) if db != null else {}
	var o_dial: int = int(Dictionary(sect.get("dials", {})).get("openness", 2))
	var st: float = _player_standing(db, holder, player)
	var c: Dictionary = constants(gd)
	if st <= float(c.get("hostile_threshold", -30)) or _is_player_at_war_with(db, player, sect):
		return {"ok": false, "fee": 0, "reason": "hostile_or_war", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect"}
	if player != null and player.sect_id != "":
		if player.sect_id == holder or (str(sect.get("lord_id", "")) != "" and player.sect_id == str(sect.get("lord_id", ""))):
			return {"ok": true, "fee": 0, "reason": "", "access_tier": "member", "holder_id": holder, "holder_kind": "sect"}
	if player != null and bool(Dictionary(rec.get("patron_ids", {})).get(player.id, false)):
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "patron", "holder_id": holder, "holder_kind": "sect"}
	if o_dial <= 0:
		return {"ok": false, "fee": 0, "reason": "sect_closed", "access_tier": "refused", "holder_id": holder, "holder_kind": "sect"}
	if st >= float(c.get("honored_standing", 75)):
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "honored", "holder_id": holder, "holder_kind": "sect"}
	var kd: Dictionary = kind_def(gd, str(rec.get("kind", "")))
	var fee_base: int = int(kd.get("fee_base", 0))
	if fee_base <= 0:
		return {"ok": true, "fee": 0, "reason": "", "access_tier": "passive", "holder_id": holder, "holder_kind": "sect"}
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_scale: float = float(r_scales[clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)])
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var st_mult: float = float(c.get("standing_discount_friendly", 0.5)) if st >= float(c.get("friendly_standing", 40)) else (1.0 - float(c.get("standing_slope", 0.002)) * st)
	var fee: int = maxi(1, round_half_up(float(fee_base) * r_scale * o_mult * st_mult))
	return {"ok": true, "fee": fee, "reason": "", "access_tier": "outsider", "holder_id": holder, "holder_kind": "sect"}


## Checks whether an active Signature Landmark Perk at [param place_or_id] is usable for [param player].
## Free tiers (`unheld`, `own_ground`, `member`, `patron`, `honored`) apply automatically; paid continuous-cadence
## outsiders (`thuong_hoi_quan`, `tang_kinh_cac`, `linh_dien`, `tu_linh_dai_tran`) require an active pass in
## `player.gp_access_toggles` unless [param require_toggle_for_paid] is false.
static func is_active_perk_enabled(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	require_toggle_for_paid: bool = true
) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "no_project", "refinement": 0, "stage": 0, "kind": "", "place_id": ""}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "missing_place", "refinement": 0, "stage": 0, "kind": "", "place_id": ""}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = place_record(db, pid)
	if rec.is_empty():
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "no_project", "refinement": 0, "stage": 0, "kind": "", "place_id": pid}
	var kind: String = str(rec.get("kind", ""))
	if expected_kind != "" and kind != expected_kind:
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "none", "reason": "wrong_kind", "refinement": 0, "stage": 0, "kind": kind, "place_id": pid}
	if not is_perk_active(gd, rec):
		return {"ok": false, "active": false, "fee": 0, "holder_id": "", "access_tier": "locked", "reason": "monument_incomplete", "refinement": 0, "stage": effective_stage(rec), "kind": kind, "place_id": pid}
	var chk: Dictionary = access_check(gd, db, player, place)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"active": false,
			"fee": 0,
			"holder_id": str(chk.get("holder_id", "")),
			"access_tier": str(chk.get("access_tier", "refused")),
			"reason": str(chk.get("reason", "refused")),
			"refinement": effective_refinement(gd, rec),
			"stage": effective_stage(rec),
			"kind": kind,
			"place_id": pid,
		}
	var fee: int = int(chk.get("fee", 0))
	var cadence: String = str(chk.get("cadence", ""))
	if require_toggle_for_paid and fee > 0 and (cadence == "seasonal" or cadence == "yearly_array"):
		var toggled: bool = player != null and player.gp_access_toggles.has(pid)
		if not toggled:
			return {
				"ok": true,
				"active": false,
				"fee": fee,
				"holder_id": str(chk.get("holder_id", "")),
				"access_tier": str(chk.get("access_tier", "outsider")),
				"reason": "pass_not_enabled",
				"refinement": effective_refinement(gd, rec),
				"stage": effective_stage(rec),
				"kind": kind,
				"place_id": pid,
			}
	return {
		"ok": true,
		"active": true,
		"fee": fee,
		"holder_id": str(chk.get("holder_id", "")),
		"access_tier": str(chk.get("access_tier", "")),
		"reason": "",
		"refinement": effective_refinement(gd, rec),
		"stage": effective_stage(rec),
		"kind": kind,
		"place_id": pid,
	}


## Charges a per-use outsider access fee (`dan_lo`, `tinh_that`) via `MoneyLedger.player_pay(..., "sect:" + holder_id, fee, "great_project_fee")`.
## Returns `{ok, paid, fee, holder_id, access_tier, reason}`.
static func charge_per_use_perk_fee(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	expected_kind: String = "",
	allow_partial_stage: bool = false
) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = place_record(db, pid)
	if rec.is_empty() or (expected_kind != "" and str(rec.get("kind", "")) != expected_kind):
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": "", "access_tier": "none", "reason": ""}
	var chk: Dictionary = access_check_lever(gd, db, player, place) if allow_partial_stage else access_check(gd, db, player, place)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "paid": 0, "fee": 0, "holder_id": str(chk.get("holder_id", "")), "access_tier": str(chk.get("access_tier", "refused")), "reason": str(chk.get("reason", "refused"))}
	var fee: int = int(chk.get("fee", 0))
	var holder_id: String = str(chk.get("holder_id", ""))
	if fee <= 0 or holder_id == "" or holder_kind(holder_id) != "sect":
		return {"ok": true, "paid": 0, "fee": 0, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "")), "reason": ""}
	if player == null or player.linh_thach < fee:
		return {"ok": false, "paid": 0, "fee": fee, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "outsider")), "reason": "insufficient_stones"}
	var paid: int = MoneyLedger.player_pay(db, player, "sect:" + holder_id, fee, "great_project_fee")
	return {"ok": paid >= fee, "paid": paid, "fee": fee, "holder_id": holder_id, "access_tier": str(chk.get("access_tier", "outsider")), "reason": "" if paid >= fee else "insufficient_stones"}


## Resolves the dominant vein element (`moc`/`hoa`/`tho`/`kim`/`thuy`) for a `linh_mach_cu` at [param place].
static func vein_element_for_place(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary = {}) -> String:
	var explicit_e: String = str(rec.get("vein_element", ""))
	if _BASE_ELEMENTS.has(explicit_e):
		return explicit_e
	var pe: String = str(place.get("element", ""))
	if _BASE_ELEMENTS.has(pe):
		return pe
	# Check same-province spirit_vein / hot_spring places first.
	var vid: String = str(place.get("province_id", ""))
	if db != null and vid != "":
		var prov: Dictionary = db.peek_record(Provinces.TABLE, vid)
		if not prov.is_empty():
			for raw_pid in Array(prov.get("places", [])):
				var vp: Dictionary = db.peek_record("places", str(raw_pid))
				var vk: String = str(vp.get("kind", ""))
				if vk == "spirit_vein" or vk == "hot_spring":
					var ve: String = _dominant_base_element(vp)
					if ve != "":
						return ve
	return _dominant_base_element(place)


static func _dominant_base_element(place: Dictionary) -> String:
	if place.is_empty():
		return ""
	var pe: String = str(place.get("element", ""))
	if _BASE_ELEMENTS.has(pe):
		return pe
	var qi_v: Variant = place.get("qi", null)
	if not (qi_v is Dictionary):
		return ""
	var qi: Dictionary = qi_v as Dictionary
	var src: Dictionary = {}
	if qi.get("natural", null) is Dictionary and not (qi["natural"] as Dictionary).is_empty():
		src = qi["natural"] as Dictionary
	elif qi.get("shares", null) is Dictionary:
		src = qi["shares"] as Dictionary
	var best_e: String = ""
	var best_v: float = -1.0
	for e in _BASE_ELEMENTS:
		var v: float = float(src.get(e, 0.0))
		if v > best_v:
			best_v = v
			best_e = e
	return best_e if best_v > 0.0 else ""


# --- 1 & 2. Land Qi, Settled Cap, Element Push & Layer-1 Array Upkeep ---------------------

## Returns place-scoped Layer-2 density bonus from `tu_linh_dai_tran` (`ΔD2u`) or `linh_mach_cu` (`ΔD2p`).
## Returns `{total, d2u, d2p, kind, label, breakdown}`.
static func place_density_bonus(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty():
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": "", "label": "", "breakdown": null}
	var s_eff: int = effective_stage(rec)
	if s_eff <= 0:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": str(rec.get("kind", "")), "label": "", "breakdown": null}
	var r_eff: int = effective_refinement(gd, rec)
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = kind_def(gd, kind)
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var d2u: float = 0.0
	var d2p: float = 0.0
	if kind == "tu_linh_dai_tran":
		d2u = l_eff(float(ps.get("density_d2u", 0.12)), s_eff, r_eff)
	elif kind == "linh_mach_cu":
		d2p = l_eff(float(ps.get("density_d2p", 0.05)), s_eff, r_eff)
	else:
		return {"total": 0.0, "d2u": 0.0, "d2p": 0.0, "kind": kind, "label": "", "breakdown": null}
	var total: float = d2u + d2p
	var lbl: String = "%s (%s)" % [str(kd.get("name_en", kind)), str(kd.get("name_vi", kind))]
	var bd := Breakdown.new("Great Project Density")
	bd.add(lbl, total)
	return {"total": total, "d2u": d2u, "d2p": d2p, "kind": kind, "label": lbl, "breakdown": bd}


## Returns `tu_linh_dai_tran` city `settled_density_cap` lift (`< +0.30`, `1.80 -> < 2.10`).
## Returns `{lift, active, kind, label, breakdown}`.
static func settled_cap_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"lift": 0.0, "active": false, "kind": "", "label": "", "breakdown": null}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"lift": 0.0, "active": false, "kind": "", "label": "", "breakdown": null}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tu_linh_dai_tran" or not is_perk_active(gd, rec):
		return {"lift": 0.0, "active": false, "kind": str(rec.get("kind", "")), "label": "", "breakdown": null}
	var r_eff: int = effective_refinement(gd, rec)
	var kd: Dictionary = kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var lift: float = a_cap(true, r_eff, float(pk.get("settled_density_cap_m", 0.30)), float(pk.get("settled_density_cap_c", 0.5)))
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Settled Density Cap Lift")
	bd.add(lbl, lift)
	return {"lift": lift, "active": true, "kind": "tu_linh_dai_tran", "label": lbl, "breakdown": bd}


## Returns `linh_mach_cu` vein element share push `Δs_2 = +5 * (s + ln(1+R))` at [param place_or_id].
## Returns `{element, push, kind, label}`.
static func place_element_push(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "linh_mach_cu":
		return {"element": "", "push": 0.0, "kind": "", "label": ""}
	var s_eff: int = effective_stage(rec)
	if s_eff <= 0:
		return {"element": "", "push": 0.0, "kind": "linh_mach_cu", "label": ""}
	var elem: String = vein_element_for_place(gd, db, place, rec)
	if elem == "":
		return {"element": "", "push": 0.0, "kind": "linh_mach_cu", "label": ""}
	var r_eff: int = effective_refinement(gd, rec)
	var kd: Dictionary = kind_def(gd, "linh_mach_cu")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var push: float = l_eff(float(ps.get("vein_element_push", 5.0)), s_eff, r_eff)
	return {"element": elem, "push": push, "kind": "linh_mach_cu", "label": str(kd.get("name_en", "Vein Canal"))}


## Returns `tu_linh_dai_tran` Layer-1 yearly `Tụ Linh Trận` upkeep multiplier (`H_red(1+R, 0.20)`, min `1` LT, F5-gated).
## Returns `{mult, active, min_upkeep, fee, access_tier, label, breakdown}`.
static func layer1_array_upkeep_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"mult": 1.0, "active": false, "min_upkeep": 1, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tu_linh_dai_tran", true)
	if not bool(st.active):
		return {"mult": 1.0, "active": false, "min_upkeep": 1, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = kind_def(gd, "tu_linh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var mult: float = h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20)))
	var min_up: int = maxi(1, int(pk.get("layer1_array_upkeep_min", 1)))
	var lbl: String = str(kd.get("perk_name_en", "Qi Spiral Convergence"))
	var bd := Breakdown.new("Tụ Linh Trận Yearly Upkeep")
	bd.base("Base upkeep multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "active": true, "min_upkeep": min_up, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}


# --- 2 & 3. Herb Fit, Reserve Drain, Province Herb/Cap/Infra/Shock, Private Field Age -----

## Applies `linh_mach_cu` Living Vein Irrigation divide-the-miss `D_miss(fit, 0.25, 1 + R)` at [param place_or_id].
## If [param herb_element] is non-empty, applies when it matches the vein's element (or when vein element is unset).
## Returns `{fit, base_fit, active, vein_element, label, breakdown}`.
static func herb_fit_apply(gd: GameData, db: WorldDB, place_or_id: Variant, base_fit: float, herb_element: String = "") -> Dictionary:
	var bf: float = clampf(base_fit, 0.0, 1.0)
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "linh_mach_cu" or not is_perk_active(gd, rec):
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": "", "label": "", "breakdown": null}
	var ve: String = vein_element_for_place(gd, db, place, rec)
	if herb_element != "" and ve != "" and herb_element != ve:
		return {"fit": bf, "base_fit": bf, "active": false, "vein_element": ve, "label": "", "breakdown": null}
	var r_eff: int = effective_refinement(gd, rec)
	var kd: Dictionary = kind_def(gd, "linh_mach_cu")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var fit_p: float = d_miss(bf, float(pk.get("herb_fit_cm", 0.25)), float(1 + r_eff))
	var lbl: String = str(kd.get("perk_name_en", "Living Vein Irrigation"))
	var bd := Breakdown.new("Herb Fit")
	bd.base("Base herb fit", bf)
	bd.add(lbl, fit_p - bf)
	return {"fit": fit_p, "base_fit": bf, "active": true, "vein_element": ve, "label": lbl, "breakdown": bd}


## Returns `linh_mach_cu` excess reserve drain multiplier (`min` in province) for [param site_kind].
## STRICTLY returns `1.0` for `linh_thach` (`exclude_site_kinds`, `AC-GP-11`).
static func reserve_drain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, site_kind: String) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 1.0
	var kd: Dictionary = kind_def(gd, "linh_mach_cu")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var excl: Array = Array(pk.get("exclude_site_kinds", ["linh_thach"]))
	if _str_array_has(excl, site_kind) or site_kind == "linh_thach":
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_drain: float = float(pk.get("reserve_drain_c", 0.25))
	var best: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_mach_cu":
			continue
		if not is_perk_active(gd, rec):
			continue
		var m: float = h_red(float(1 + effective_refinement(gd, rec)), c_drain)
		if m < best:
			best = m
	return best


## Batch O(K) map `province_id -> non-linh_thach reserve drain multiplier` for `MapProduction.season`.
static func reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	var out := {}
	if gd == null or db == null or db.count(TABLE) == 0:
		return out
	var pk: Dictionary = Dictionary(kind_def(gd, "linh_mach_cu").get("perk", {}))
	var c_drain: float = float(pk.get("reserve_drain_c", 0.25))
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "linh_mach_cu" or not is_perk_active(gd, rec):
			continue
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var m: float = h_red(float(1 + effective_refinement(gd, rec)), c_drain)
		if not out.has(vid) or m < float(out[vid]):
			out[vid] = m
	return out


## Sums additive `linh_dien` province herb output `out[gp, herb]` and mortal population capacity `cap_b`
## across all active `linh_dien` monuments in [param province_or_id] (`AC-GP-28`).
## Returns `{herb_out, cap_b, breakdown}`.
static func province_herb_out_and_cap(gd: GameData, db: WorldDB, province_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"herb_out": 0.0, "cap_b": 0.0, "breakdown": null}
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return {"herb_out": 0.0, "cap_b": 0.0, "breakdown": null}
	var kd: Dictionary = kind_def(gd, "linh_dien")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var per_herb: float = float(ps.get("herb_out", 150.0))
	var per_cap: float = float(ps.get("cap_b", 0.04))
	var herb_out: float = 0.0
	var cap_b: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_dien":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0:
			continue
		var r_eff: int = effective_refinement(gd, rec)
		herb_out += l_eff(per_herb, s_eff, r_eff)
		cap_b += l_eff(per_cap, s_eff, r_eff)
	var bd: Breakdown = null
	if herb_out > 0.0:
		bd = Breakdown.new("Spirit Field Terraces (Linh Điền)")
		bd.add(str(kd.get("name_en", "Spirit Field Terraces")), herb_out)
	return {"herb_out": herb_out, "cap_b": cap_b, "breakdown": bd}


## Sums additive `infra[gp]` across `thien_the` (`+300`), `thuong_hoi_quan` (`+350`), and `hai_de` (`+400`)
## in [param province_or_id] (`AC-GP-28`).
static func province_infra_bonus(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 0.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 0.0
	var total: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid:
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0:
			continue
		var kind: String = str(rec.get("kind", ""))
		var per_inf: float = float(Dictionary(kind_def(gd, kind).get("per_stage", {})).get("infra", 0.0))
		if per_inf > 0.0:
			total += l_eff(per_inf, s_eff, effective_refinement(gd, rec))
	return total


## Batch O(K) province bonus maps `{infra: {vid: float}, cap_b: {vid: float}, herb_out: {vid: float}}`
## for `Provinces._sync_bstats_packed` and `Provinces._season`.
static func province_flow_maps(gd: GameData, db: WorldDB) -> Dictionary:
	var infra_map := {}
	var capb_map := {}
	var herb_map := {}
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"infra": infra_map, "cap_b": capb_map, "herb_out": herb_map}
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0:
			continue
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var kind: String = str(rec.get("kind", ""))
		var ps: Dictionary = Dictionary(kind_def(gd, kind).get("per_stage", {}))
		var r_eff: int = effective_refinement(gd, rec)
		var per_inf: float = float(ps.get("infra", 0.0))
		if per_inf > 0.0:
			infra_map[vid] = float(infra_map.get(vid, 0.0)) + l_eff(per_inf, s_eff, r_eff)
		var per_cap: float = float(ps.get("cap_b", 0.0))
		if per_cap > 0.0:
			capb_map[vid] = float(capb_map.get(vid, 0.0)) + l_eff(per_cap, s_eff, r_eff)
		var per_herb: float = float(ps.get("herb_out", 0.0))
		if per_herb > 0.0:
			herb_map[vid] = float(herb_map.get(vid, 0.0)) + l_eff(per_herb, s_eff, r_eff)
	return {"infra": infra_map, "cap_b": capb_map, "herb_out": herb_map}


## Returns multiplicative shock mitigation (`min` multiplier in province) for `Provinces._apply_event_hits`:
## - `"raid"` / `"beast_tide"`: `ho_thanh_dai_tran` `H_red(E, 0.25)`
## - `"blight"`: completed `linh_dien` `H_red(1 + R, 0.40)`
static func province_shock_mult(gd: GameData, db: WorldDB, province_or_id: Variant, event_kind: String) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var best: float = 1.0
	if event_kind == "raid" or event_kind == "beast_tide":
		var c_sh: float = float(Dictionary(kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("shock_c", 0.25))
		for rec_v in db.all(TABLE):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "ho_thanh_dai_tran":
				continue
			var e_val: float = eff_scale_e(gd, rec)
			if e_val > 0.0:
				var m: float = h_red(e_val, c_sh)
				if m < best:
					best = m
	elif event_kind == "blight":
		var c_bl: float = float(Dictionary(kind_def(gd, "linh_dien").get("perk", {})).get("blight_c", 0.40))
		for rec_v in db.all(TABLE):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "linh_dien":
				continue
			if not is_perk_active(gd, rec):
				continue
			var m: float = h_red(float(1 + effective_refinement(gd, rec)), c_bl)
			if m < best:
				best = m
	return best


## Returns `linh_dien` Century Terrace direct `Δage` multiplier `1 + A_cap(M=0.10, c_a=0.5) < 1.10` (F5-gated;
## NEVER routed through logarithmic `hgp`). Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func private_field_age_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "linh_dien", true)
	if not bool(st.active):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var kd: Dictionary = kind_def(gd, "linh_dien")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, int(st.refinement), float(pk.get("field_age_m", 0.10)), float(pk.get("field_age_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Century Terrace Microclimate"))
	var bd := Breakdown.new("Private Spirit Field Aging")
	bd.base("Base aging multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}


# --- 4 & 6. Travel Terrain, Hazard, Arrival Eta & Harbour Port Routes ---------------------

## True if [param biome_name] is a mountain / karst / highland / gorge biome eligible for `thien_the` terrain cut.
static func is_mountain_biome(biome_name: String) -> bool:
	var n: String = biome_name.strip_edges().to_lower()
	return _MOUNTAIN_BIOMES.has(n) or _MOUNTAIN_BIOMES.has(n.replace("_", " "))


## Returns `thien_the` terrain cost multiplier `H_red(E, 0.15)` (`min` in province) for mountain/karst/highland/gorge tiles.
static func travel_terrain_mult(gd: GameData, db: WorldDB, province_or_id: Variant, biome_name: String) -> float:
	if gd == null or db == null or db.count(TABLE) == 0 or not is_mountain_biome(biome_name):
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_tc: float = float(Dictionary(kind_def(gd, "thien_the").get("per_stage", {})).get("terrain_cost_c", 0.15))
	var best: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "thien_the":
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val > 0.0:
			var m: float = h_red(e_val, c_tc)
			if m < best:
				best = m
	return best


## Returns `thien_the` province encounter hazard multiplier `H_red(1 + R, 0.30)` (`min` in province).
static func travel_hazard_mult(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 1.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 1.0
	var c_hz: float = float(Dictionary(kind_def(gd, "thien_the").get("perk", {})).get("hazard_c", 0.30))
	var best: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "thien_the":
			continue
		if not is_perk_active(gd, rec):
			continue
		var m: float = h_red(float(1 + effective_refinement(gd, rec)), c_hz)
		if m < best:
			best = m
	return best


## Returns `thien_the` arrival leftover-season cultivation multiplier `1 + A_cap(M=0.20, c_a=0.5) < 1.20` at destination.
## Returns `{mult, bonus, active, label, breakdown}`.
static func travel_arrival_eta_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "thien_the" or not is_perk_active(gd, rec):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "label": "", "breakdown": null}
	var kd: Dictionary = kind_def(gd, "thien_the")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, effective_refinement(gd, rec), float(pk.get("arrival_eta_m", 0.20)), float(pk.get("arrival_eta_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Lantern Sky-Bridge Waystation"))
	var bd := Breakdown.new("Arrival Cultivation Efficiency")
	bd.base("Base efficiency", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "label": lbl, "breakdown": bd}


## Returns `hai_de` coastal/river port route time multiplier `H_red(E, 0.12)` and storm/encounter hazard multiplier
## `H_red(1 + R, 0.35)` (`min` in province / at port place). Returns `{time_mult, hazard_mult, active}`.
static func port_route_mult(gd: GameData, db: WorldDB, province_or_place_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"time_mult": 1.0, "hazard_mult": 1.0, "active": false}
	var vid: String = ""
	var pid: String = ""
	if province_or_place_id is Dictionary:
		var d: Dictionary = province_or_place_id as Dictionary
		if d.has("province_id"):
			vid = str(d.get("province_id", ""))
			pid = str(d.get("id", ""))
		else:
			vid = str(d.get("id", ""))
	else:
		var s_id: String = str(province_or_place_id)
		var p_rec: Dictionary = db.peek_record("places", s_id)
		if not p_rec.is_empty():
			pid = s_id
			vid = str(p_rec.get("province_id", ""))
		else:
			vid = s_id
	var kd: Dictionary = kind_def(gd, "hai_de")
	var c_sp: float = float(Dictionary(kd.get("per_stage", {})).get("port_speed_c", 0.12))
	var c_hz: float = float(Dictionary(kd.get("perk", {})).get("port_hazard_c", 0.35))
	var best_t: float = 1.0
	var best_h: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "hai_de":
			continue
		var match_v: bool = (vid != "" and str(rec.get("province_id", "")) == vid) or (pid != "" and str(rec.get("place_id", "")) == pid)
		if not match_v:
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val > 0.0:
			var mt: float = h_red(e_val, c_sp)
			if mt < best_t:
				best_t = mt
		if is_perk_active(gd, rec):
			var mh: float = h_red(float(1 + effective_refinement(gd, rec)), c_hz)
			if mh < best_h:
				best_h = mh
	return {"time_mult": best_t, "hazard_mult": best_h, "active": best_t < 1.0 or best_h < 1.0}


## Batch O(K) travel modifier lookup keyed by `province_id` and `region_id` for `Travel.plan`.
static func travel_modifier_maps(gd: GameData, db: WorldDB) -> Dictionary:
	var by_prov := {}
	var by_reg := {}
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"by_prov": by_prov, "by_reg": by_reg}
	var tt_kd: Dictionary = kind_def(gd, "thien_the")
	var c_tc: float = float(Dictionary(tt_kd.get("per_stage", {})).get("terrain_cost_c", 0.15))
	var c_thz: float = float(Dictionary(tt_kd.get("perk", {})).get("hazard_c", 0.30))
	var hd_kd: Dictionary = kind_def(gd, "hai_de")
	var c_ps: float = float(Dictionary(hd_kd.get("per_stage", {})).get("port_speed_c", 0.12))
	var c_phz: float = float(Dictionary(hd_kd.get("perk", {})).get("port_hazard_c", 0.35))
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var kind: String = str(rec.get("kind", ""))
		if kind != "thien_the" and kind != "hai_de":
			continue
		var e_val: float = eff_scale_e(gd, rec)
		if e_val <= 0.0:
			continue
		var vid: String = str(rec.get("province_id", ""))
		var pid: String = str(rec.get("place_id", ""))
		var place: Dictionary = db.peek_record("places", pid)
		var rid: String = str(place.get("region_id", ""))
		if vid == "" and not place.is_empty():
			vid = str(place.get("province_id", ""))
		var complete: bool = is_perk_active(gd, rec)
		var r_eff: int = effective_refinement(gd, rec)
		var entry: Dictionary = by_prov.get(vid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0})
		if kind == "thien_the":
			entry["terrain_mult"] = minf(float(entry["terrain_mult"]), h_red(e_val, c_tc))
			if complete:
				entry["hazard_mult"] = minf(float(entry["hazard_mult"]), h_red(float(1 + r_eff), c_thz))
		else:
			entry["port_time_mult"] = minf(float(entry["port_time_mult"]), h_red(e_val, c_ps))
			if complete:
				entry["port_hazard_mult"] = minf(float(entry["port_hazard_mult"]), h_red(float(1 + r_eff), c_phz))
		if vid != "":
			by_prov[vid] = entry
		if rid != "":
			var r_ent: Dictionary = by_reg.get(rid, {"terrain_mult": 1.0, "hazard_mult": 1.0, "port_time_mult": 1.0, "port_hazard_mult": 1.0})
			r_ent["terrain_mult"] = minf(float(r_ent["terrain_mult"]), float(entry["terrain_mult"]))
			r_ent["hazard_mult"] = minf(float(r_ent["hazard_mult"]), float(entry["hazard_mult"]))
			r_ent["port_time_mult"] = minf(float(r_ent["port_time_mult"]), float(entry["port_time_mult"]))
			r_ent["port_hazard_mult"] = minf(float(r_ent["port_hazard_mult"]), float(entry["port_hazard_mult"]))
			by_reg[rid] = r_ent
	return {"by_prov": by_prov, "by_reg": by_reg}


# --- 5, 6, 7. Economy, Market VIP Broker, Water-Link Tau, Trade/Military Safe Equiv -------

## Returns `hai_de` Formula F water/port market-link transport threshold `τ` multiplier (`min` across endpoints, `AC-GP-28`).
static func water_link_tau_mult(gd: GameData, db: WorldDB, market_a_id: String, market_b_id: String) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 1.0
	var c_tau: float = float(Dictionary(kind_def(gd, "hai_de").get("perk", {})).get("water_tau_c", 0.25))
	var regs := {}
	for mid in [market_a_id, market_b_id]:
		if mid == "":
			continue
		var m_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, mid)
		var m_regs: Variant = m_rec.get("regions", null)
		if m_regs is Dictionary:
			for rid in (m_regs as Dictionary).keys():
				regs[str(rid)] = true
	if regs.is_empty():
		return 1.0
	var best: float = 1.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "hai_de" or not is_perk_active(gd, rec):
			continue
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		var rid: String = str(place.get("region_id", ""))
		if rid == "":
			var pv: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", "")))
			rid = str(pv.get("region_id", ""))
		if not regs.has(rid):
			continue
		var m: float = h_red(float(1 + effective_refinement(gd, rec)), c_tau)
		if m < best:
			best = m
	return best


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` in [param region_id], or across a market's regions).
static func region_trade_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(TABLE) == 0:
		return 0.0
	var per_tr: float = float(Dictionary(kind_def(gd, "thuong_hoi_quan").get("per_stage", {})).get("trade_equiv", 0.5))
	var best: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "thuong_hoi_quan":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0:
			continue
		if _record_region_id(db, rec) != region_id:
			continue
		var v: float = l_eff(per_tr, s_eff, effective_refinement(gd, rec))
		if v > best:
			best = v
	return best


## Returns `thuong_hoi_quan` Trade-level equivalent (`max` across all regions served by [param market_rec]).
static func market_trade_equiv(gd: GameData, db: WorldDB, market_rec: Dictionary) -> float:
	if gd == null or db == null or market_rec.is_empty() or db.count(TABLE) == 0:
		return 0.0
	var regs_v: Variant = market_rec.get("regions", null)
	if not (regs_v is Dictionary):
		return 0.0
	var best: float = 0.0
	for rid in (regs_v as Dictionary).keys():
		var v: float = region_trade_equiv(gd, db, str(rid))
		if v > best:
			best = v
	return best


## Sums additive `ho_thanh_dai_tran` Military-level equivalent into province `safe_v` (`AC-GP-28`).
static func province_military_safe_equiv(gd: GameData, db: WorldDB, province_or_id: Variant) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 0.0
	var vid: String = str((province_or_id as Dictionary).get("id", "")) if province_or_id is Dictionary else str(province_or_id)
	if vid == "":
		return 0.0
	var per_mil: float = float(Dictionary(kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5))
	var total: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != vid or str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff > 0:
			total += l_eff(per_mil, s_eff, effective_refinement(gd, rec))
	return total


## Returns `ho_thanh_dai_tran` Military-level equivalent for [param region_id] (`max` of province additive sums).
static func region_military_safe_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(TABLE) == 0:
		return 0.0
	var per_mil: float = float(Dictionary(kind_def(gd, "ho_thanh_dai_tran").get("per_stage", {})).get("military_equiv", 0.5))
	var by_prov := {}
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0 or _record_region_id(db, rec) != region_id:
			continue
		var vid: String = str(rec.get("province_id", ""))
		by_prov[vid] = float(by_prov.get(vid, 0.0)) + l_eff(per_mil, s_eff, effective_refinement(gd, rec))
	var best: float = 0.0
	for v_val in by_prov.values():
		if float(v_val) > best:
			best = float(v_val)
	return best


## Returns `thuong_hoi_quan` Guild Broker Exchange (VIP Broker) terms at [param place_or_id] for [param player] (F5-gated).
## `bm_eff = 1.30 + 0.20 / (1 + 0.25(1+R))` MUST route strictly BEFORE `universal_buy_floor` (`0.84`, `AC-GP-10`).
## Returns `{active, dp_mult, bm_eff, universal_buy_floor, fee, access_tier, label, breakdown}`.
static func market_vip_terms(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"active": false, "dp_mult": 1.0, "bm_eff": -1.0, "universal_buy_floor": 0.84, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "thuong_hoi_quan", true)
	if not bool(st.active):
		return {"active": false, "dp_mult": 1.0, "bm_eff": -1.0, "universal_buy_floor": 0.84, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = kind_def(gd, "thuong_hoi_quan")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var dp_mult: float = 1.0 + float(pk.get("slip_dp_c", 0.35)) * float(1 + r_eff)
	var bm_floor: float = float(pk.get("bm_floor", 1.30))
	var bm_base: float = float(pk.get("bm_base", 1.50))
	var bm_c: float = float(pk.get("bm_c", 0.25))
	var bm_eff: float = bm_floor + (bm_base - bm_floor) * h_red(float(1 + r_eff), bm_c)
	var ufloor: float = float(pk.get("universal_buy_floor", 0.84))
	var lbl: String = str(kd.get("perk_name_en", "Guild Broker Exchange"))
	var bd := Breakdown.new("VIP Broker Exchange")
	bd.base("Finished buy markup", bm_base)
	bd.add(lbl, bm_eff - bm_base)
	return {
		"active": true,
		"dp_mult": dp_mult,
		"bm_eff": bm_eff,
		"universal_buy_floor": ufloor,
		"fee": int(st.fee),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd,
	}


# --- 7 & 8. Sect Defense (F8), Scripture Intake/Institutions, Study Hall, Archive Shelves -

## Returns `ho_thanh_dai_tran` F8 `def` lift (`max` per region across intact completed monuments, `AC-GP-28`).
## Baseline is `1.20` in defender's seat region (`1.20 -> < 1.28`) and `1.00` in non-seat regions (`1.00 -> < 1.08`).
## Returns `{bonus, def_mult, base_def, active, label, breakdown}`.
static func region_defense_bonus(gd: GameData, db: WorldDB, region_id: String, is_seat: bool = false, base_seat_def: float = 1.20) -> Dictionary:
	var base_def: float = base_seat_def if is_seat else 1.0
	if gd == null or db == null or region_id == "" or db.count(TABLE) == 0:
		return {"bonus": 0.0, "def_mult": base_def, "base_def": base_def, "active": false, "label": "", "breakdown": null}
	var kd: Dictionary = kind_def(gd, "ho_thanh_dai_tran")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var m_def: float = float(pk.get("def_m", 0.08))
	var c_def: float = float(pk.get("def_c", 0.5))
	var best: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "ho_thanh_dai_tran" or not is_perk_active(gd, rec):
			continue
		if _record_region_id(db, rec) != region_id:
			continue
		var b: float = a_cap(true, effective_refinement(gd, rec), m_def, c_def)
		if b > best:
			best = b
	var lbl: String = str(kd.get("perk_name_en", "Script-Banded Bastion Dome"))
	var bd: Breakdown = null
	if best > 0.0:
		bd = Breakdown.new("Regional Defense (F8)")
		bd.base("Seat defense" if is_seat else "Regional defense", base_def)
		bd.add(lbl, best)
	return {"bonus": best, "def_mult": base_def + best, "base_def": base_def, "active": best > 0.0, "label": lbl, "breakdown": bd}


## Returns `tang_kinh_cac` sect-scoped intake tier-roll bonus and Institutions stock/board equivalent
## (`max` across all active `tang_kinh_cac` monuments held by [param sect_id], never summed, `AC-GP-28`).
## Returns `{intake_tier_bonus, institutions_equiv, active, breakdown}`.
static func sect_scripture_bonus(gd: GameData, db: WorldDB, sect_id: String) -> Dictionary:
	if gd == null or db == null or sect_id == "" or db.count(TABLE) == 0:
		return {"intake_tier_bonus": 0.0, "institutions_equiv": 0.0, "active": false, "breakdown": null}
	var kd: Dictionary = kind_def(gd, "tang_kinh_cac")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var per_tier: float = float(ps.get("intake_tier_roll", 0.15))
	var per_inst: float = float(ps.get("institutions_equiv", 1.0))
	var best_tier: float = 0.0
	var best_inst: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "tang_kinh_cac":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0:
			continue
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", "")))
		var prov: Dictionary = _resolve_province(db, place, str(rec.get("province_id", "")))
		if gp_holder(db, place, prov, rec) != sect_id:
			continue
		var r_eff: int = effective_refinement(gd, rec)
		var tb: float = l_eff(per_tier, s_eff, r_eff)
		var ib: float = l_eff(per_inst, s_eff, r_eff)
		if tb > best_tier:
			best_tier = tb
		if ib > best_inst:
			best_inst = ib
	var bd: Breakdown = null
	if best_tier > 0.0 or best_inst > 0.0:
		bd = Breakdown.new("Scripture Pavilion (Tàng Kinh Các)")
		bd.add("Intake tier roll", best_tier)
	return {"intake_tier_bonus": best_tier, "institutions_equiv": best_inst, "active": best_tier > 0.0 or best_inst > 0.0, "breakdown": bd}


## Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier `1 + A_cap(M=0.25, c_a=0.5) < 1.25` (F5-gated).
## Returns `{mult, bonus, active, fee, access_tier, label, breakdown}`.
static func study_mastery_mult(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": 0, "access_tier": "none", "label": "", "breakdown": null}
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tang_kinh_cac", true)
	if not bool(st.active):
		return {"mult": 1.0, "bonus": 0.0, "active": false, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": "", "breakdown": null}
	var kd: Dictionary = kind_def(gd, "tang_kinh_cac")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var bonus: float = a_cap(true, int(st.refinement), float(pk.get("mastery_m", 0.25)), float(pk.get("mastery_c", 0.5)))
	var mult: float = 1.0 + bonus
	var lbl: String = str(kd.get("perk_name_en", "Grand Archive Study Hall"))
	var bd := Breakdown.new("Technique Mastery Speed")
	bd.base("Base mastery multiplier", 1.0)
	bd.mul(lbl, mult)
	return {"mult": mult, "bonus": bonus, "active": true, "fee": int(st.fee), "access_tier": str(st.access_tier), "label": lbl, "breakdown": bd}


## Returns `tang_kinh_cac` extra manual/blueprint shelf slots at [param place_or_id]: `+1` at Stage 3, `+2` at `R >= 4`, hard-capped at `2`.
static func archive_extra_slots(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 0
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return 0
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tang_kinh_cac" or not is_perk_active(gd, rec):
		return 0
	var pk: Dictionary = Dictionary(kind_def(gd, "tang_kinh_cac").get("perk", {}))
	var r_eff: int = effective_refinement(gd, rec)
	var base_s: int = int(pk.get("extra_shelf_base", 1))
	var r4_s: int = int(pk.get("extra_shelf_r4", 2))
	var r4_min: int = int(pk.get("extra_shelf_r4_min_r", 4))
	var cap_s: int = int(pk.get("extra_shelf_cap", 2))
	return mini(cap_s, r4_s if r_eff >= r4_min else base_s)


# --- 9. Great Furnace (Đan Lô): Regional CraftEconomy.ps_at & Seat Kiln -------------------

## Returns `dan_lo` regional hall-level equivalent (`max` in [param region_id], `AC-GP-28`) for `CraftEconomy.ps_at` (pill & artifact).
static func region_craft_ps_equiv(gd: GameData, db: WorldDB, region_id: String) -> float:
	if gd == null or db == null or region_id == "" or db.count(TABLE) == 0:
		return 0.0
	var per_ps: float = float(Dictionary(kind_def(gd, "dan_lo").get("per_stage", {})).get("craft_ps_hall_equiv", 1.5))
	var best: float = 0.0
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("kind", "")) != "dan_lo":
			continue
		var s_eff: int = effective_stage(rec)
		if s_eff <= 0 or _record_region_id(db, rec) != region_id:
			continue
		var v: float = l_eff(per_ps, s_eff, effective_refinement(gd, rec))
		if v > best:
			best = v
	return best


## Returns `dan_lo` seat craft bonuses at [param place_or_id] for [param player] (F5-gated, per-use outsider fee):
## - Per-stage lever (`s_eff >= 1`): `craft_divider_pts = +4 * (s + ln(1+R))` into `alchemy_success` / `refining_success` (clamped `[0.05, 0.95]`)
## - Signature Perk (`is_perk_active`):
##   - `fuel_mult_gp = 0.70 + 0.30 / (1 + 0.25(1+R))` (`>= 0.70`) for non-breakthrough Alchemy & bound/Mode-A Refining (`1.0` for Unbound Custom Forging)
##   - `unbound_fuel_cut_bonus = A_cap(M=0.12, c_a=0.5)` (`< 0.12`) added into `fuel_cut_raw` for Unbound Custom Forging (`0.0` for bound ops)
##   - `grade_heat_bonus = A_cap(M=0.08, c_a=0.5)` (`< 0.08`) for Artifact Refining `grade_heat`
##   - `alchemy_rho_bonus = A_cap(M=0.05, c_a=0.5)` (`< 0.05`) for Alchemy surplus `ρ`
## Returns `{active, perk_active, craft_divider_pts, fuel_mult_gp, unbound_fuel_cut_bonus, grade_heat_bonus, alchemy_rho_bonus, fee, holder_id, access_tier, label, breakdown}`.
static func seat_craft_bonus(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_or_id: Variant,
	is_unbound: bool = false
) -> Dictionary:
	var neutral := {
		"active": false,
		"perk_active": false,
		"craft_divider_pts": 0.0,
		"fuel_mult_gp": 1.0,
		"unbound_fuel_cut_bonus": 0.0,
		"grade_heat_bonus": 0.0,
		"alchemy_rho_bonus": 0.0,
		"fee": 0,
		"holder_id": "",
		"access_tier": "none",
		"label": "",
		"breakdown": null,
	}
	if gd == null or db == null or db.count(TABLE) == 0:
		return neutral
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return neutral
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "dan_lo":
		return neutral
	var s_eff: int = effective_stage(rec)
	if s_eff <= 0:
		return neutral
	var chk: Dictionary = access_check_lever(gd, db, player, place)
	if not bool(chk.get("ok", false)):
		neutral["access_tier"] = str(chk.get("access_tier", "refused"))
		neutral["holder_id"] = str(chk.get("holder_id", ""))
		return neutral
	var r_eff: int = effective_refinement(gd, rec)
	var perk_on: bool = is_perk_active(gd, rec)
	var kd: Dictionary = kind_def(gd, "dan_lo")
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var div_pts: float = l_eff(float(ps.get("seat_craft_divider", 4.0)), s_eff, r_eff)
	var fuel_mult: float = 1.0
	var unb_cut: float = 0.0
	var gh_bonus: float = 0.0
	var rho_bonus: float = 0.0
	if perk_on:
		if is_unbound:
			unb_cut = a_cap(true, r_eff, float(pk.get("unbound_fuel_cut_m", 0.12)), float(pk.get("unbound_fuel_cut_c", 0.5)))
		else:
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			fuel_mult = f_floor + (1.0 - f_floor) * h_red(float(1 + r_eff), float(pk.get("fuel_c", 0.25)))
		gh_bonus = a_cap(true, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
		rho_bonus = a_cap(true, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
	var lbl: String = str(kd.get("perk_name_en", "Earth-Vein Master Kiln")) if perk_on else str(kd.get("name_en", "Great Furnace"))
	var bd := Breakdown.new("Great Furnace (Đan Lô)")
	bd.add("Seat craft divider", div_pts)
	if perk_on and not is_unbound:
		bd.mul(lbl + " fuel", fuel_mult)
	return {
		"active": true,
		"perk_active": perk_on,
		"craft_divider_pts": div_pts,
		"fuel_mult_gp": fuel_mult,
		"unbound_fuel_cut_bonus": unb_cut,
		"grade_heat_bonus": gh_bonus,
		"alchemy_rho_bonus": rho_bonus,
		"fee": int(chk.get("fee", 0)),
		"holder_id": str(chk.get("holder_id", "")),
		"access_tier": str(chk.get("access_tier", "")),
		"label": lbl,
		"breakdown": bd,
	}


# --- 10. Sanctuary (Tĩnh Thất): Scar Protection, Max Grade Lift, Breakthrough Pavilion ---

## Returns `tinh_that` battle-scar density loss multiplier `H_red(E, 0.40)` at [param place_or_id].
static func scar_mult(gd: GameData, db: WorldDB, place_or_id: Variant) -> float:
	if gd == null or db == null or db.count(TABLE) == 0:
		return 1.0
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return 1.0
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tinh_that":
		return 1.0
	var e_val: float = eff_scale_e(gd, rec)
	if e_val <= 0.0:
		return 1.0
	var c_sc: float = float(Dictionary(kind_def(gd, "tinh_that").get("per_stage", {})).get("scar_c", 0.40))
	return h_red(e_val, c_sc)


## Returns `tinh_that` residence `max_grade` lift (`+1` at Stage 1, `+2` at Stage 2+, capped at `5`; honors `grade_realm_min`).
## Returns `{lift, cap, active}`.
static func max_grade_lift(gd: GameData, db: WorldDB, place_or_id: Variant) -> Dictionary:
	if gd == null or db == null or db.count(TABLE) == 0:
		return {"lift": 0, "cap": 5, "active": false}
	var place: Dictionary = _resolve_place(db, place_or_id)
	if place.is_empty():
		return {"lift": 0, "cap": 5, "active": false}
	var rec: Dictionary = place_record(db, str(place.get("id", "")))
	if rec.is_empty() or str(rec.get("kind", "")) != "tinh_that":
		return {"lift": 0, "cap": 5, "active": false}
	var s_eff: int = effective_stage(rec)
	if s_eff <= 0:
		return {"lift": 0, "cap": 5, "active": false}
	var ps: Dictionary = Dictionary(kind_def(gd, "tinh_that").get("per_stage", {}))
	var by_s: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
	var cap: int = int(ps.get("max_grade_cap", 5))
	var lift: int = int(by_s[clampi(s_eff - 1, 0, by_s.size() - 1)]) if not by_s.is_empty() else 0
	return {"lift": lift, "cap": cap, "active": lift > 0}


## Computes effective residence `max_grade` at [param place_or_id], applying `tinh_that` lift capped at `5`.
static func effective_max_grade(gd: GameData, db: WorldDB, place_or_id: Variant) -> int:
	var place: Dictionary = _resolve_place(db, place_or_id)
	var base_g: int = int(MapWorks.cfg(gd).get("max_grade", {}).get(str(place.get("kind", "")), 1))
	if db == null or db.count(TABLE) == 0 or place.is_empty():
		return base_g
	var ml: Dictionary = max_grade_lift(gd, db, place)
	if not bool(ml.active):
		return base_g
	return mini(int(ml.cap), base_g + int(ml.lift))


## Returns `tinh_that` Still-Mind Breakthrough Pavilion bonus at [param place_or_id] for [param player] (F5-gated;
## free at unheld wild sites like `Place 181`).
## - `q_extras_pp = A_cap(true, R, 3.0, 0.5)` (`< 3.0 pp`; `1.00 pp` at `R = 0`, routed strictly inside `q_extras_ceiling_pp = 10 pp`)
## - `backlash_mult = H_red(1 + R, 0.25)` (`0.80` at `R = 0`, applied to `failure_tam_ma_gain` and qi-deviation chance)
## Returns `{active, q_extras_pp, backlash_mult, fee, holder_id, access_tier, label, breakdown}`.
static func breakthrough_pavilion_bonus(gd: GameData, db: WorldDB, player: Character, place_or_id: Variant) -> Dictionary:
	var neutral := {
		"active": false,
		"q_extras_pp": 0.0,
		"backlash_mult": 1.0,
		"fee": 0,
		"holder_id": "",
		"access_tier": "none",
		"label": "",
		"breakdown": null,
	}
	if gd == null or db == null or db.count(TABLE) == 0:
		return neutral
	var st: Dictionary = is_active_perk_enabled(gd, db, player, place_or_id, "tinh_that", false)
	if not bool(st.active):
		neutral["fee"] = int(st.fee)
		neutral["holder_id"] = str(st.holder_id)
		neutral["access_tier"] = str(st.access_tier)
		return neutral
	var r_eff: int = int(st.refinement)
	var kd: Dictionary = kind_def(gd, "tinh_that")
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var q_pp: float = a_cap(true, r_eff, float(pk.get("q_extras_pp_m", 3.0)), float(pk.get("q_extras_c", 0.5)))
	var bl_m: float = h_red(float(1 + r_eff), float(pk.get("backlash_c", 0.25)))
	var lbl: String = str(kd.get("perk_name_en", "Still-Mind Breakthrough Pavilion"))
	var bd := Breakdown.new("Breakthrough Pavilion (Tĩnh Thất)")
	bd.add(lbl, q_pp / 100.0)
	return {
		"active": true,
		"q_extras_pp": q_pp,
		"backlash_mult": bl_m,
		"fee": int(st.fee),
		"holder_id": str(st.holder_id),
		"access_tier": str(st.access_tier),
		"label": lbl,
		"breakdown": bd,
	}


static func _record_region_id(db: WorldDB, rec: Dictionary) -> String:
	if db == null or rec.is_empty():
		return ""
	var pid: String = str(rec.get("place_id", ""))
	if pid != "":
		var place: Dictionary = db.peek_record("places", pid)
		var r_p: String = str(place.get("region_id", ""))
		if r_p != "":
			return r_p
	var vid: String = str(rec.get("province_id", ""))
	if vid != "":
		var prov: Dictionary = db.peek_record(Provinces.TABLE, vid)
		return str(prov.get("region_id", ""))
	return ""


# --- Internal Helpers ---------------------------------------------------------------------

static func _matches_kind_predicate(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary, kd: Dictionary, opts: Dictionary) -> bool:
	if kd.is_empty():
		return false
	var elig_v: Variant = kd.get("eligibility", null)
	if not (elig_v is Dictionary):
		return false
	var elig: Dictionary = elig_v as Dictionary
	var pkind: String = str(place.get("kind", ""))

	var always_v: Variant = elig.get("always_place_kinds", null)
	if always_v is Array and _str_array_has(always_v as Array, pkind):
		return true

	var allowed_v: Variant = elig.get("place_kinds", null)
	if allowed_v is Array and not (allowed_v as Array).is_empty():
		if not _str_array_has(allowed_v as Array, pkind):
			return false

	if bool(elig.get("require_market", false)):
		var is_mkt: bool = false
		if place.has("market"):
			is_mkt = bool(place["market"])
		elif gd != null and gd.registry != null and gd.registry.has_file("world_generation"):
			var wg_kinds: Dictionary = gd.file("world_generation").get("continent", {}).get("kinds", {})
			is_mkt = bool(Dictionary(wg_kinds.get(pkind, {})).get("market", false))
		if not is_mkt:
			return false

	var any_v: Variant = elig.get("any_of", null)
	if not (any_v is Array) or (any_v as Array).is_empty():
		return true

	var pgeo: Dictionary = place_static_geo(gd, place)
	var vgeo: Dictionary = province_static_geo(gd, province)
	for raw_clause in any_v as Array:
		if raw_clause is Dictionary and _eval_clause(gd, db, place, province, pgeo, vgeo, raw_clause as Dictionary, opts):
			return true
	return false


static func _eval_clause(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary, pgeo: Dictionary, vgeo: Dictionary, clause: Dictionary, opts: Dictionary) -> bool:
	if clause.has("place_kind_in"):
		return _str_array_has(clause["place_kind_in"] as Array, str(place.get("kind", "")))
	if clause.has("place_biome_in"):
		var b_norm: String = _norm_biome(str(pgeo.get("biome", "")))
		for raw_b in clause["place_biome_in"] as Array:
			if _norm_biome(str(raw_b)) == b_norm:
				return true
		return false
	if clause.has("place_flag"):
		var fl: String = str(clause["place_flag"])
		if fl == "famous":
			return bool(place.get("famous", false))
		return bool(pgeo.get(fl, place.get(fl, false)))
	if bool(clause.get("place_river_and_province_coast", false)):
		return bool(pgeo.get("river", false)) and bool(vgeo.get("coast", false))
	if clause.has("place_density_min"):
		return float(pgeo.get("density", 0.0)) >= float(clause["place_density_min"]) - 1e-9
	if clause.has("place_elevation_km_min"):
		return float(pgeo.get("elevation_km", 0.0)) >= float(clause["place_elevation_km_min"]) - 1e-9
	if clause.has("province_river_tiles_gt"):
		return int(vgeo.get("river_tiles", 0)) > int(clause["province_river_tiles_gt"])
	if clause.has("province_elev_max_min"):
		return float(vgeo.get("elev_max", 0.0)) >= float(clause["province_elev_max_min"]) - 1e-9
	if clause.has("province_land_share_min"):
		var land: Dictionary = vgeo.get("land", {})
		var share: float = 0.0
		var biomes_v: Variant = clause.get("province_land_biomes", [])
		if biomes_v is Array:
			for raw_b in biomes_v as Array:
				share += float(land.get(str(raw_b), 0.0))
		return share >= float(clause["province_land_share_min"]) - 1e-9
	if clause.has("province_has_place_kind"):
		var target_kinds: Array = clause["province_has_place_kind"] as Array
		return _province_contains_any_kind(db, province, target_kinds)
	if clause.has("max_tile_dist_to_kinds"):
		var target_kinds: Array = clause["max_tile_dist_to_kinds"] as Array
		var max_d: float = float(clause.get("max_tile_dist", 0.0))
		return _min_tile_dist_to_kinds(gd, db, pgeo, target_kinds) <= max_d + 1e-9
	if bool(clause.get("province_borders_foreign_great_sect", false)):
		return _province_borders_foreign_great_sect(db, province)
	if clause.has("holder_specialty_in"):
		var spec: String = _holder_specialty(db, place, province)
		return spec != "" and _str_array_has(clause["holder_specialty_in"] as Array, spec)
	if bool(clause.get("phase2_own_ground_blessed_peak", false)):
		if not bool(opts.get("phase2_own_ground", false)):
			return false
		if bool(opts.get("blessed_peak", false)):
			return true
		var qi_v: Variant = place.get("qi", null)
		if qi_v is Dictionary:
			var l3_v: Variant = (qi_v as Dictionary).get("layer3", null)
			if l3_v is Array:
				for item in l3_v as Array:
					if item is Dictionary and bool((item as Dictionary).get("active", false)):
						return true
		return false
	return false


static func _province_contains_any_kind(db: WorldDB, province: Dictionary, target_kinds: Array) -> bool:
	if db == null or province.is_empty():
		return false
	var pl_ids: Variant = province.get("places", null)
	if not (pl_ids is Array):
		return false
	for raw_pid in pl_ids as Array:
		var p: Dictionary = db.peek_record("places", str(raw_pid))
		if not p.is_empty() and _str_array_has(target_kinds, str(p.get("kind", ""))):
			return true
	return false


static func _min_tile_dist_to_kinds(gd: GameData, db: WorldDB, pgeo: Dictionary, target_kinds: Array) -> float:
	if not bool(pgeo.get("has_tile", false)):
		return INF
	var origin: Vector2i = pgeo["tile"] as Vector2i
	var ox: float = float(origin.x)
	var oy: float = float(origin.y)
	var best_sq: float = INF

	if bool(pgeo.get("in_continent", false)) and gd != null:
		var idx: Dictionary = _geo_index(gd)
		var st_map: Dictionary = idx.get("site_tiles", {})
		for raw_tk in target_kinds:
			var tk: String = str(raw_tk)
			var pts_v: Variant = st_map.get(tk, null)
			if pts_v is PackedVector2Array:
				var pts: PackedVector2Array = pts_v as PackedVector2Array
				for i in pts.size():
					var pt: Vector2 = pts[i]
					var dx: float = ox - pt.x
					var dy: float = oy - pt.y
					var d2: float = dx * dx + dy * dy
					if d2 < best_sq:
						best_sq = d2
	elif db != null:
		for p_v in db.all("places"):
			if not (p_v is Dictionary):
				continue
			var q: Dictionary = p_v as Dictionary
			if not _str_array_has(target_kinds, str(q.get("kind", ""))):
				continue
			var qt: Vector2i = _parse_tile(q.get("tile", null))
			if qt.x < 0 or qt.y < 0:
				continue
			var dx: float = ox - float(qt.x)
			var dy: float = oy - float(qt.y)
			var d2: float = dx * dx + dy * dy
			if d2 < best_sq:
				best_sq = d2

	return sqrt(best_sq) if best_sq < INF else INF


static func _province_borders_foreign_great_sect(db: WorldDB, province: Dictionary) -> bool:
	if db == null or province.is_empty():
		return false
	var my_holder: String = _region_holder(db, str(province.get("region_id", "")))
	if my_holder == "":
		return false
	var nbs_v: Variant = province.get("neighbours", null)
	if not (nbs_v is Array):
		return false
	for raw_nb in nbs_v as Array:
		var nb_vid: String = ""
		if raw_nb is Dictionary:
			nb_vid = str((raw_nb as Dictionary).get("province", ""))
		elif raw_nb is String:
			nb_vid = str(raw_nb)
		if nb_vid == "":
			continue
		var nb_v: Dictionary = db.peek_record("provinces", nb_vid)
		if nb_v.is_empty():
			continue
		var nb_holder: String = _region_holder(db, str(nb_v.get("region_id", "")))
		if nb_holder != "" and nb_holder != my_holder:
			return true
	return false


static func _region_holder(db: WorldDB, region_id: String) -> String:
	if db == null or region_id == "":
		return ""
	var r: Dictionary = db.peek_record("regions", region_id)
	return str(r.get("holder", ""))


static func _holder_specialty(db: WorldDB, place: Dictionary, province: Dictionary) -> String:
	if db == null:
		return ""
	var cand_ids: Array[String] = []
	var s_id: String = str(place.get("sect_id", ""))
	if s_id != "":
		cand_ids.append(s_id)
	var h_id: String = str(place.get("holder", ""))
	if h_id != "" and not cand_ids.has(h_id):
		cand_ids.append(h_id)
	if not province.is_empty():
		var payer_id: String = ProvinceBuildings.payer(db, province)
		if payer_id != "" and not cand_ids.has(payer_id):
			cand_ids.append(payer_id)
	for cid in cand_ids:
		var s: Dictionary = db.peek_record("sects", cid)
		if not s.is_empty():
			var spec: String = str(s.get("specialty", ""))
			if spec != "":
				return spec
	return ""


static func _resolve_place(db: WorldDB, place_or_id: Variant) -> Dictionary:
	if place_or_id is Dictionary:
		return place_or_id as Dictionary
	if place_or_id is String and db != null:
		return db.get_record("places", str(place_or_id))
	return {}


static func _resolve_province(db: WorldDB, place: Dictionary, province_or_id: Variant) -> Dictionary:
	if province_or_id is Dictionary and not (province_or_id as Dictionary).is_empty():
		return province_or_id as Dictionary
	if province_or_id is String and str(province_or_id) != "" and db != null:
		return db.get_record("provinces", str(province_or_id))
	var vid: String = str(place.get("province_id", ""))
	if vid != "" and db != null:
		return db.get_record("provinces", vid)
	return {}


static func _compare_records(a: Variant, b: Variant) -> bool:
	var da: Dictionary = a as Dictionary if a is Dictionary else {}
	var db_r: Dictionary = b as Dictionary if b is Dictionary else {}
	var ca: int = int(da.get("continent_id", -1))
	var cb: int = int(db_r.get("continent_id", -1))
	var a_valid: bool = ca >= 0
	var b_valid: bool = cb >= 0
	if a_valid and b_valid and ca != cb:
		return ca < cb
	if a_valid != b_valid:
		return a_valid
	return str(da.get("place_id", da.get("id", ""))) < str(db_r.get("place_id", db_r.get("id", "")))


static func _province_num_id(vid: String) -> int:
	if vid.begins_with("v"):
		var suffix: String = vid.substr(1)
		if suffix.is_valid_int():
			return suffix.to_int()
	elif vid.is_valid_int():
		return vid.to_int()
	return -1


static func _parse_tile(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return Vector2i(-1, -1)


static func _norm_biome(b: String) -> String:
	return b.strip_edges().to_lower().replace("_", " ")


static func _str_array_has(arr: Array, target: String) -> bool:
	for item in arr:
		if str(item) == target:
			return true
	return false


static func _contains_substring(v: Variant, needle: String) -> bool:
	if v is String:
		return (v as String).to_lower().contains(needle)
	if v is Array:
		for item in v as Array:
			if _contains_substring(item, needle):
				return true
	elif v is Dictionary:
		var d: Dictionary = v as Dictionary
		for k in d.keys():
			if str(k).to_lower().contains(needle) or _contains_substring(d[k], needle):
				return true
	return false


# --- Pure-Peek Query, Manifest, Refusal Mapping & Structured Breakdown Helpers (Story 004) --

## Maps a backend Great Projects refusal code to its canonical Tier-1 `gp.refusal.*` key (`UX A3`, `ADR-0010`).
## Explicitly maps `abode_requirements_not_met -> gp.refusal.grade_or_density_low`.
static func refusal_loc_key(reason: String) -> String:
	var r: String = reason.strip_edges()
	if r == "":
		return ""
	if r.begins_with("gp.refusal."):
		return r
	if _REFUSAL_LOC_KEYS.has(r):
		return str(_REFUSAL_LOC_KEYS[r])
	return "gp.refusal." + r


## Loads `assets/map/places/stages/manifest.json` once into a read-only cache indexed by `"<cid>:<kind>:<stage>"`
## (excluding `"level"` entries) so `GameQuery` precomputes stage art metadata without `FileAccess` in `src/ui/`.
static func stage_manifest_entry(continent_id: int, kind: String, stage: int) -> Dictionary:
	if continent_id < 0 or kind == "" or stage <= 0:
		return {}
	_ensure_stage_manifest_loaded()
	var key: String = "%d:%s:%d" % [continent_id, kind, stage]
	_geo_mutex.lock()
	var hit: Variant = _stage_manifest_idx.get(key, null)
	_geo_mutex.unlock()
	if hit is Dictionary:
		return (hit as Dictionary).duplicate(true)
	return {}


## Resolves the near-map stage sprite metadata `{stage_sprite_key, has_custom_stage_art, tile, size_tiles}`
## for [param rec] (handling `"intact"`, `"damaged"` -> `stage - 1`, and `"unpaid"` -> built `stage`).
static func stage_sprite_info(rec: Dictionary, place: Dictionary = {}) -> Dictionary:
	var fallback_tile: Array = []
	var pt: Variant = place.get("tile", null)
	if pt is Array and (pt as Array).size() >= 2:
		fallback_tile = [int((pt as Array)[0]), int((pt as Array)[1])]
	elif pt is Vector2i:
		fallback_tile = [int((pt as Vector2i).x), int((pt as Vector2i).y)]
	if rec.is_empty():
		return {"stage_sprite_key": "", "has_custom_stage_art": false, "tile": fallback_tile, "size_tiles": 0.0}
	var cid: int = int(rec.get("continent_id", place.get("continent_id", -1)))
	var kind: String = str(rec.get("kind", ""))
	var st: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var stg: int = int(rec.get("stage", 0))
	var display_stage: int = 0
	if st == STANDING_INTACT:
		display_stage = stg
	elif st == STANDING_DAMAGED:
		display_stage = maxi(0, stg - 1)
	elif st == STANDING_UNPAID:
		display_stage = stg
	var entry: Dictionary = stage_manifest_entry(cid, kind, display_stage)
	if not entry.is_empty():
		return {
			"stage_sprite_key": str(entry.get("file", "")),
			"has_custom_stage_art": str(entry.get("file", "")) != "",
			"tile": Array(entry.get("tile", fallback_tile)).duplicate(),
			"size_tiles": float(entry.get("size_tiles", 0.0)),
		}
	return {"stage_sprite_key": "", "has_custom_stage_art": false, "tile": fallback_tile, "size_tiles": 0.0}


static func _ensure_stage_manifest_loaded() -> void:
	_geo_mutex.lock()
	if _stage_manifest_loaded:
		_geo_mutex.unlock()
		return
	_geo_mutex.unlock()
	var built: Dictionary = {}
	if FileAccess.file_exists(STAGE_MANIFEST_PATH):
		var raw: String = FileAccess.get_file_as_string(STAGE_MANIFEST_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var stages_v: Variant = (parsed as Dictionary).get("stages", null)
			if stages_v is Array:
				for item_v in stages_v as Array:
					if not (item_v is Dictionary):
						continue
					var item: Dictionary = item_v as Dictionary
					var k: String = str(item.get("kind", ""))
					if k == "" or k == "level":
						continue
					var cid: int = int(item.get("place", -1))
					var stg: int = int(item.get("stage", 0))
					var fname: String = str(item.get("file", ""))
					if cid < 0 or stg <= 0 or fname == "":
						continue
					var tile_arr: Array = []
					var tv: Variant = item.get("tile", null)
					if tv is Array and (tv as Array).size() >= 2:
						tile_arr = [int((tv as Array)[0]), int((tv as Array)[1])]
					built["%d:%s:%d" % [cid, k, stg]] = {
						"file": fname,
						"tile": tile_arr,
						"size_tiles": float(item.get("size_tiles", 0.0)),
					}
	_geo_mutex.lock()
	if not _stage_manifest_loaded:
		_stage_manifest_idx = built
		_stage_manifest_loaded = true
	_geo_mutex.unlock()


## Pure read-only wrapper for player standing with [param sect_id].
static func player_standing(db: WorldDB, sect_id: String, player: Character) -> float:
	return _player_standing(db, sect_id, player)


## Pure read-only wrapper checking whether [param player]'s sect is at war with [param sect].
static func is_player_at_war_with(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	return _is_player_at_war_with(db, player, sect)


## Pure read-only wrapper checking presence rules for continuous/active perk access.
static func player_present_for_access(player: Character, place_id: String, kind: String) -> bool:
	return _player_present_for_access(player, place_id, kind)


## Pure read-only Earth purity upkeep discount fraction `clamp(tho_purity * tho_upkeep_cut_per_purity, 0, 0.9)`.
static func tho_upkeep_cut(gd: GameData, tho_purity: float) -> float:
	var tho_per: float = 0.004
	if gd != null and gd.registry != null and gd.registry.has_file(MapWorks.DATA_FILE):
		tho_per = float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004))
	return clampf(tho_purity * tho_per, 0.0, 0.9)


## Pure read-only estimate of seasonal NPC allocation for a sect-held funding pool (zero mutations).
static func estimate_npc_allocation(gd: GameData, db: WorldDB, rec: Dictionary, holder_id: String) -> int:
	if gd == null or db == null or rec.is_empty() or holder_id == "" or holder_kind(holder_id) != "sect":
		return 0
	if str(rec.get("work_phase", PHASE_IDLE)) != PHASE_FUNDING:
		return 0
	if str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_UNPAID:
		return 0
	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt)
	if rem_lt <= 0:
		return 0
	var pending: int = int(rec.get("pending_npc_alloc", 0))
	if pending > 0:
		return mini(rem_lt, pending)
	var sect: Dictionary = db.peek_record("sects", holder_id)
	if sect.is_empty() or str(sect.get("status", "active")) != "active":
		return 0
	var vid: String = str(rec.get("province_id", ""))
	if _is_contested_war_province(db, vid):
		return 0
	var treas: float = float(sect.get("treasury", 0.0))
	if treas <= 0.0:
		return 0
	var share: float = float(constants(gd).get("gp_invest_share", 0.25))
	var est_track: float = maxf(0.0, float(sect.get("income_last", treas * 0.1)))
	var est: int = int(floor(est_track * share))
	return mini(rem_lt, maxi(0, est))


## Structured Formula F1 `Breakdown.to_dict()` for stage/refinement step [param e] at [param free_lvl].
static func cost_breakdown(gd: GameData, k: String, e: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Stage Cost")
	var bc: float = base_cost(gd, k, e)
	bd.base("Base step cost", bc)
	var ts: float = float(constants(gd).get("track_surcharge", 2.0))
	var over: int = maxi(0, e - free_lvl)
	if over > 0:
		bd.mul("Above free level (%d > %d)" % [e, free_lvl], pow(ts, float(over)))
	var guard: int = cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(stage_cost(gd, k, e, free_lvl))
	return out


## Structured Formula F6 `Breakdown.to_dict()` for repairing [param damaged_stage] at [param free_lvl].
static func repair_cost_breakdown(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> Dictionary:
	var bd := Breakdown.new("Repair Cost")
	var sc: int = stage_cost(gd, k, damaged_stage, free_lvl)
	var rf: float = float(constants(gd).get("repair_frac", 0.5))
	bd.base("Stage %d cost" % damaged_stage, float(sc))
	bd.mul("Repair fraction", rf)
	var guard: int = cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard), "Overflow guard", "ceil")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(repair_cost(gd, k, damaged_stage, free_lvl))
	return out


## Structured Formula F2 `Breakdown.to_dict()` for seasonal upkeep (sect or Earth-discounted player ground).
static func upkeep_breakdown(gd: GameData, k: String, s: int, r: int, is_player_ground: bool, tho_purity: float = 0.0) -> Dictionary:
	var bd := Breakdown.new("Seasonal Upkeep")
	if gd == null or k == "" or s <= 0 or not is_upkept(gd, k):
		bd.base("Permanent (0 upkeep)", 0.0)
		return bd.to_dict()
	var c_base: float = cumulative_base_cost(gd, k, s, r)
	var u_gp: float = float(constants(gd).get("u_gp", 0.005))
	bd.base("Cumulative base cost", c_base)
	bd.mul("Seasonal upkeep rate", u_gp)
	if is_player_ground:
		var cut: float = tho_upkeep_cut(gd, tho_purity)
		if cut > 0.0:
			bd.add_pct("Earth purity discount", -cut * 100.0)
		var guard: int = cost_int_guard(gd)
		bd.clamp_to(1.0, float(guard), "Minimum upkeep", "range")
		var out_pg: Dictionary = bd.to_dict()
		out_pg["total"] = float(upkeep_player_ground(gd, k, s, r, tho_purity))
		return out_pg
	var guard_s: int = cost_int_guard(gd)
	bd.clamp_to(0.0, float(guard_s), "Overflow guard", "ceil")
	var out_s: Dictionary = bd.to_dict()
	out_s["total"] = float(upkeep_season(gd, k, s, r))
	return out_s


## Structured Formula F4 per-stage lever breakdown list (`[{id, label_key, value, value_text, aggregation, breakdown, breakdown_steps}]`).
static func lever_breakdowns_for(gd: GameData, db: WorldDB, place: Dictionary, rec: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if gd == null or rec.is_empty():
		return out
	var kind: String = str(rec.get("kind", ""))
	if kind == "":
		return out
	var kd: Dictionary = kind_def(gd, kind)
	var ps: Dictionary = Dictionary(kd.get("per_stage", {}))
	var s_eff: int = effective_stage(rec)
	var r_eff: int = effective_refinement(gd, rec)
	var e_arg: float = eff_scale_e(gd, rec)

	match kind:
		"tu_linh_dai_tran":
			var per: float = float(ps.get("density_d2u", 0.12))
			var val: float = l_eff(per, s_eff, r_eff)
			var bd := _make_lever_bd("Place Density", per, s_eff, r_eff, val)
			out.append(_lever_entry("density_d2u", "gp.lever.density_d2u", val, "+%.2f" % val, "place", bd))
		"linh_mach_cu":
			var per_d: float = float(ps.get("density_d2p", 0.05))
			var val_d: float = l_eff(per_d, s_eff, r_eff)
			out.append(_lever_entry("density_d2p", "gp.lever.density_d2p", val_d, "+%.2f" % val_d, "place", _make_lever_bd("Place Density", per_d, s_eff, r_eff, val_d)))
			var per_e: float = float(ps.get("vein_element_push", 5.0))
			var val_e: float = l_eff(per_e, s_eff, r_eff)
			out.append(_lever_entry("vein_element_push", "gp.lever.vein_element_push", val_e, "+%.1f" % val_e, "place", _make_lever_bd("Vein Element Share", per_e, s_eff, r_eff, val_e)))
		"linh_dien":
			var per_h: float = float(ps.get("herb_out", 150.0))
			var val_h: float = l_eff(per_h, s_eff, r_eff)
			out.append(_lever_entry("herb_out", "gp.lever.herb_out", val_h, "+%.0f" % val_h, "sum", _make_lever_bd("Province Herb Output", per_h, s_eff, r_eff, val_h)))
			var per_c: float = float(ps.get("cap_b", 0.04))
			var val_c: float = l_eff(per_c, s_eff, r_eff)
			out.append(_lever_entry("cap_b", "gp.lever.cap_b", val_c, "+%.1f%%" % (val_c * 100.0), "sum", _make_lever_bd("Population Capacity", per_c, s_eff, r_eff, val_c)))
		"thien_the":
			var per_i: float = float(ps.get("infra", 300.0))
			var val_i: float = l_eff(per_i, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_i, "+%.0f" % val_i, "sum", _make_lever_bd("Province Infrastructure", per_i, s_eff, r_eff, val_i)))
			var tc_c: float = float(ps.get("terrain_cost_c", 0.15))
			var mult_t: float = h_red(e_arg, tc_c)
			var bd_t := Breakdown.new("Mountain Terrain Cost")
			bd_t.base("Base cost multiplier", 1.0)
			if e_arg > 0.0:
				bd_t.mul("Cloud Ladder reduction", mult_t)
			out.append(_lever_entry("terrain_cost", "gp.lever.terrain_cost", mult_t, "×%.3f" % mult_t, "min", bd_t))
		"thuong_hoi_quan":
			var per_iq: float = float(ps.get("infra", 350.0))
			var val_iq: float = l_eff(per_iq, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_iq, "+%.0f" % val_iq, "sum", _make_lever_bd("Province Infrastructure", per_iq, s_eff, r_eff, val_iq)))
			var per_tr: float = float(ps.get("trade_equiv", 0.5))
			var val_tr: float = l_eff(per_tr, s_eff, r_eff)
			out.append(_lever_entry("trade_equiv", "gp.lever.trade_equiv", val_tr, "+%.2f" % val_tr, "max", _make_lever_bd("Trade Track Equivalent", per_tr, s_eff, r_eff, val_tr)))
		"hai_de":
			var per_ih: float = float(ps.get("infra", 400.0))
			var val_ih: float = l_eff(per_ih, s_eff, r_eff)
			out.append(_lever_entry("infra", "gp.lever.infra", val_ih, "+%.0f" % val_ih, "sum", _make_lever_bd("Province Infrastructure", per_ih, s_eff, r_eff, val_ih)))
			var ps_c: float = float(ps.get("port_speed_c", 0.12))
			var mult_p: float = h_red(e_arg, ps_c)
			var bd_p := Breakdown.new("Port Route Time")
			bd_p.base("Base travel time", 1.0)
			if e_arg > 0.0:
				bd_p.mul("Harbour Works speed", mult_p)
			out.append(_lever_entry("port_speed", "gp.lever.port_speed", mult_p, "×%.3f" % mult_p, "min", bd_p))
		"ho_thanh_dai_tran":
			var sc_c: float = float(ps.get("shock_c", 0.25))
			var mult_s: float = h_red(e_arg, sc_c)
			var bd_s := Breakdown.new("Raid & Tide Shock")
			bd_s.base("Base shock damage", 1.0)
			if e_arg > 0.0:
				bd_s.mul("Warding Wall mitigation", mult_s)
			out.append(_lever_entry("shock_reduction", "gp.lever.shock_reduction", mult_s, "×%.3f" % mult_s, "min", bd_s))
			var per_m: float = float(ps.get("military_equiv", 0.5))
			var val_m: float = l_eff(per_m, s_eff, r_eff)
			out.append(_lever_entry("military_equiv", "gp.lever.military_equiv", val_m, "+%.2f" % val_m, "max", _make_lever_bd("Military Track Equivalent", per_m, s_eff, r_eff, val_m)))
		"tang_kinh_cac":
			var per_in: float = float(ps.get("intake_tier_roll", 0.15))
			var val_in: float = l_eff(per_in, s_eff, r_eff)
			out.append(_lever_entry("intake_tier_roll", "gp.lever.intake_tier_roll", val_in, "+%.2f" % val_in, "max", _make_lever_bd("Disciple Intake Tier", per_in, s_eff, r_eff, val_in)))
			var per_inst: float = float(ps.get("institutions_equiv", 1.0))
			var val_inst: float = l_eff(per_inst, s_eff, r_eff)
			out.append(_lever_entry("institutions_equiv", "gp.lever.institutions_equiv", val_inst, "+%.2f" % val_inst, "max", _make_lever_bd("Institutions Equivalent", per_inst, s_eff, r_eff, val_inst)))
		"dan_lo":
			var per_cp: float = float(ps.get("craft_ps_hall_equiv", 1.5))
			var val_cp: float = l_eff(per_cp, s_eff, r_eff)
			out.append(_lever_entry("craft_ps_hall_equiv", "gp.lever.craft_ps_hall_equiv", val_cp, "+%.2f" % val_cp, "max", _make_lever_bd("Craft Hall Equivalent", per_cp, s_eff, r_eff, val_cp)))
			var div: float = maxf(1.0, float(ps.get("seat_craft_divider", 4.0)))
			var seat_b: float = e_arg / div
			var bd_sc := Breakdown.new("Seat Craft Bonus")
			bd_sc.base("Effective stage scale", e_arg)
			bd_sc.mul("Seat craft divider", 1.0 / div)
			out.append(_lever_entry("seat_craft_divider", "gp.lever.seat_craft_divider", seat_b, "+%.2f" % seat_b, "place", bd_sc))
		"tinh_that":
			var sc2_c: float = float(ps.get("scar_c", 0.40))
			var mult_sc: float = h_red(e_arg, sc2_c)
			var bd_sc2 := Breakdown.new("Breakthrough Scar Risk")
			bd_sc2.base("Base scar severity", 1.0)
			if e_arg > 0.0:
				bd_sc2.mul("Sanctuary calm", mult_sc)
			out.append(_lever_entry("scar_reduction", "gp.lever.scar_reduction", mult_sc, "×%.3f" % mult_sc, "place", bd_sc2))
			var mg_arr: Array = Array(ps.get("max_grade_by_stage", [1, 2]))
			var lift: int = 0
			if s_eff >= 1 and not mg_arr.is_empty():
				lift = int(mg_arr[clampi(s_eff - 1, 0, mg_arr.size() - 1)])
			var bd_mg := Breakdown.new("Abode Max Grade Lift")
			bd_mg.base("Stage %d max grade lift" % s_eff, float(lift))
			bd_mg.clamp_to(0.0, float(ps.get("max_grade_cap", 5)), "Max grade ceiling", "ceil")
			out.append(_lever_entry("max_grade_lift", "gp.lever.max_grade_lift", float(lift), "+%d" % lift, "place", bd_mg))
	return out


static func _make_lever_bd(title: String, per_stage: float, s_eff: int, r_eff: int, val: float) -> Breakdown:
	var bd := Breakdown.new(title)
	bd.base("Per stage", per_stage)
	var scale_f: float = float(s_eff) + (log(1.0 + float(r_eff)) if s_eff > 0 else 0.0)
	bd.mul("Stage scale (s + ln(1+R))", scale_f)
	bd.total = val
	return bd


static func _lever_entry(id: String, label_key: String, value: float, value_text: String, aggregation: String, bd: Breakdown) -> Dictionary:
	var d: Dictionary = bd.to_dict()
	return {
		"id": id,
		"label_key": label_key,
		"value": value,
		"value_text": value_text,
		"aggregation": aggregation,
		"breakdown": d,
		"breakdown_steps": Array(d.get("steps", [])).duplicate(true),
	}


## Structured Formula F4 Signature Landmark Perk `Breakdown.to_dict()` (live at `r_eff` or preview at `R = 0`).
static func perk_breakdown_for(gd: GameData, kind: String, rec: Dictionary = {}, preview_at_completion: bool = false) -> Dictionary:
	if gd == null or kind == "":
		return Breakdown.new("Signature Perk").to_dict()
	var kd: Dictionary = kind_def(gd, kind)
	var pk: Dictionary = Dictionary(kd.get("perk", {}))
	var pname: String = str(pk.get("name_en", kind))
	var active: bool = is_perk_active(gd, rec) if not rec.is_empty() else false
	var use_active: bool = active or preview_at_completion
	var r_eff: int = effective_refinement(gd, rec) if active else 0
	var bd := Breakdown.new(pname)

	match kind:
		"tu_linh_dai_tran":
			var cap_lift: float = a_cap(use_active, r_eff, float(pk.get("settled_density_cap_m", 0.30)), float(pk.get("settled_density_cap_c", 0.5)))
			var arr_mult: float = h_red(float(1 + r_eff), float(pk.get("layer1_array_upkeep_c", 0.20))) if use_active else 1.0
			bd.base("Settled density cap", 1.80)
			bd.add("Qi Spiral Convergence lift", cap_lift)
			bd.clamp_to(0.0, 2.10, "Asymptotic cap (< 2.10)", "ceil")
			bd.mul("Tụ Linh Trận yearly upkeep multiplier", arr_mult)
		"linh_mach_cu":
			var fit_c: float = float(pk.get("herb_fit_cm", 0.25))
			var drain_mult: float = h_red(float(1 + r_eff), float(pk.get("reserve_drain_c", 0.25))) if use_active else 1.0
			bd.base("Herb fit miss divisor (1 + c*(1+R))", 1.0 + fit_c * float(1 + r_eff))
			bd.mul("Reserve drain multiplier (excl. spirit stone mines)", drain_mult)
		"linh_dien":
			var bl_mult: float = h_red(float(1 + r_eff), float(pk.get("blight_c", 0.40))) if use_active else 1.0
			var age_b: float = a_cap(use_active, r_eff, float(pk.get("field_age_m", 0.10)), float(pk.get("field_age_c", 0.5)))
			bd.base("Blight loss multiplier", bl_mult)
			bd.add("Private spirit field age boost", age_b)
		"thien_the":
			var hz_mult: float = h_red(float(1 + r_eff), float(pk.get("hazard_c", 0.30))) if use_active else 1.0
			var eta_b: float = a_cap(use_active, r_eff, float(pk.get("arrival_eta_m", 0.20)), float(pk.get("arrival_eta_c", 0.5)))
			bd.base("Mountain hazard multiplier", hz_mult)
			bd.add("Arrival ETA bonus", eta_b)
		"thuong_hoi_quan":
			var slip_mult: float = h_red(float(1 + r_eff), float(pk.get("slip_dp_c", 0.35))) if use_active else 1.0
			var bm_floor: float = float(pk.get("bm_floor", 1.30))
			var bm_base: float = float(pk.get("bm_base", 1.50))
			var bm_c: float = float(pk.get("bm_c", 0.25))
			var bm_eff: float = bm_floor + (bm_base - bm_floor) * h_red(float(1 + r_eff), bm_c) if use_active else bm_base
			bd.base("Slippage multiplier", slip_mult)
			bd.mul("Broker margin (floor 1.30, buy floor 0.84)", bm_eff)
		"hai_de":
			var ph_mult: float = h_red(float(1 + r_eff), float(pk.get("port_hazard_c", 0.35))) if use_active else 1.0
			var wt_mult: float = h_red(float(1 + r_eff), float(pk.get("water_tau_c", 0.25))) if use_active else 1.0
			bd.base("Port hazard multiplier", ph_mult)
			bd.mul("Water trade tau multiplier", wt_mult)
		"ho_thanh_dai_tran":
			var def_b: float = a_cap(use_active, r_eff, float(pk.get("def_m", 0.08)), float(pk.get("def_c", 0.5)))
			var sb_mult: float = h_red(float(1 + r_eff), float(pk.get("setback_c", 0.50))) if use_active else 1.0
			bd.base("Seat defense bonus", def_b)
			bd.mul("Province setback multiplier", sb_mult)
		"tang_kinh_cac":
			var mas_b: float = a_cap(use_active, r_eff, float(pk.get("mastery_m", 0.25)), float(pk.get("mastery_c", 0.5)))
			var extra_s: int = int(pk.get("extra_shelf_r4", 2)) if r_eff >= int(pk.get("extra_shelf_r4_min_r", 4)) else int(pk.get("extra_shelf_base", 1))
			bd.base("Study mastery bonus", mas_b)
			bd.add("Extra archive shelf slots", float(extra_s if use_active else 0))
		"dan_lo":
			var f_floor: float = float(pk.get("fuel_floor", 0.70))
			var f_mult: float = f_floor + (1.0 - f_floor) * h_red(float(1 + r_eff), float(pk.get("fuel_c", 0.25))) if use_active else 1.0
			var g_heat: float = a_cap(use_active, r_eff, float(pk.get("grade_heat_m", 0.08)), float(pk.get("grade_heat_c", 0.5)))
			var rho_b: float = a_cap(use_active, r_eff, float(pk.get("alchemy_rho_m", 0.05)), float(pk.get("alchemy_rho_c", 0.5)))
			bd.base("Fuel multiplier (floor 0.70, Unbound < 0.40 cut)", f_mult)
			bd.add("Grade heat bonus", g_heat)
			bd.add("Alchemy rho bonus", rho_b)
		"tinh_that":
			var q_pp: float = a_cap(use_active, r_eff, float(pk.get("q_extras_pp_m", 3.0)), float(pk.get("q_extras_c", 0.5)))
			var bl_m: float = h_red(float(1 + r_eff), float(pk.get("backlash_c", 0.25))) if use_active else 1.0
			bd.base("Breakthrough q_extras (+pp inside 10 pp cap)", q_pp)
			bd.clamp_to(0.0, 10.0, "q_extras ceiling (10 pp)", "ceil")
			bd.mul("Backlash multiplier", bl_m)
	return bd.to_dict()


## Structured Formula F5 outsider fee `Breakdown.to_dict()`.
static func fee_breakdown_for(gd: GameData, player: Character, kind: String, chk: Dictionary) -> Dictionary:
	var bd := Breakdown.new("Outsider Access Fee")
	var tier: String = str(chk.get("access_tier", "none"))
	var fee: int = int(chk.get("fee", 0))
	if tier != "outsider" or fee <= 0:
		bd.base("Access tier (%s)" % tier, 0.0)
		return bd.to_dict()
	var kd: Dictionary = kind_def(gd, kind)
	var c: Dictionary = constants(gd)
	var fee_base: int = int(kd.get("fee_base", 0))
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_idx: int = clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)
	var r_scale: float = float(r_scales[r_idx])
	var o_dial: int = int(chk.get("open_dial", 2))
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var st: float = float(chk.get("standing", 0.0))
	var friendly_st: float = float(c.get("friendly_standing", 40))
	var st_disc: float = float(c.get("standing_discount_friendly", 0.5))
	var st_slope: float = float(c.get("standing_slope", 0.002))
	var st_mult: float = st_disc if st >= friendly_st else (1.0 - st_slope * st)
	bd.base("Base fee", float(fee_base))
	bd.mul("Realm fee scale", r_scale)
	bd.mul("Openness O%d multiplier" % o_dial, o_mult)
	bd.mul("Standing multiplier (St %.0f)" % st, st_mult)
	bd.clamp_to(1.0, INF, "Minimum outsider fee", "floor")
	var out: Dictionary = bd.to_dict()
	out["total"] = float(fee)
	return out


## Structured Formula F6 setback probability `Breakdown.to_dict()` for [param province_id].
static func setback_breakdown_for(gd: GameData, db: WorldDB, province_id: String, cause: String = "beast_tide") -> Dictionary:
	var bd := Breakdown.new("Setback Risk")
	if gd == null:
		return bd.to_dict()
	var c: Dictionary = constants(gd)
	var p_base: float = float(Dictionary(c.get("p_base", {})).get(cause, 0.25))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, province_id) if (db != null and province_id != "") else {}
	var wall_lvl: int = wall_level_in_province(gd, prov)
	var wall_k: float = float(c.get("wall_setback_k", 0.20))
	var wall_mult: float = 1.0 / (1.0 + wall_k * float(maxi(0, wall_lvl)))
	var ward_f: float = ward_factor_in_province(gd, db, province_id)
	bd.base("Base setback chance (%s)" % cause, p_base)
	if wall_lvl > 0:
		bd.mul("Province warding walls (lv %d)" % wall_lvl, wall_mult)
	if ward_f < 1.0:
		bd.mul("Warding Wall monument dome", ward_f)
	bd.clamp_to(0.0, 1.0, "Probability bounds", "range")
	return bd.to_dict()
