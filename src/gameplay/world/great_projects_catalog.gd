extends RefCounted
## Catalogue loader, static-geography index, eligibility predicates, cost/upkeep formulas, and stage-manifest cache for [GreatProjects].

const DATA_FILE := "great_projects"
const TABLE := "great_projects"
const STANDING_UNBUILT := "unbuilt"
const STANDING_INTACT := "intact"
const STANDING_UNPAID := "unpaid"
const STANDING_DAMAGED := "damaged"
const PHASE_IDLE := "idle"
const PHASE_FUNDING := "funding"
const PHASE_BUILDING := "building"
const MODE_NONE := ""
const MODE_STAGE := "stage"
const MODE_REFINEMENT := "refinement"
const MODE_REPAIR := "repair"

const _VALID_STANDING := {STANDING_UNBUILT: true, STANDING_INTACT: true, STANDING_UNPAID: true, STANDING_DAMAGED: true}
const _VALID_PHASES := {PHASE_IDLE: true, PHASE_FUNDING: true, PHASE_BUILDING: true}
const _VALID_MODES := {MODE_NONE: true, MODE_STAGE: true, MODE_REFINEMENT: true, MODE_REPAIR: true}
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
	"g_stage",
	"g_refine",
	"track_surcharge",
	"cost_int_guard",
	"u_gp",
	"ruin_seasons",
	"gp_invest_share",
	"min_pledge",
	"gp_cp_per_lt",
	"gp_st_lt_unit",
	"gp_st_cap_season",
	"patron_threshold_frac",
	"patron_lt_abs",
	"bm_floor",
	"realm_fee_scale",
	"openness_fee_mult",
	"friendly_standing",
	"honored_standing",
	"hostile_threshold",
	"p_base",
	"repair_frac",
	"gp_start_treasury_mult",
	"gp_npc_refine_max_seasons",
]
const _INT_RECORD_FIELDS: Array[String] = [
	"continent_id",
	"stage",
	"refinement",
	"damaged_stage",
	"target_cost",
	"pool_lt",
	"player_pledged_stage",
	"seasons_left",
	"unpaid_seasons",
	"completed_year",
]
const _OPT_INT_RECORD_FIELDS: Array[String] = ["pending_npc_alloc", "pending_upkeep"]
const _CUSTOM_TEXT_FIELDS: Array[String] = ["custom_name_en", "custom_name_vi", "lore_en", "lore_vi"]
const _GP_DATA_PATH := "res://assets/data/great_projects.json"
const DEFAULT_COST_INT_GUARD: int = 1000000000000000
const UPKEEP_PRIORITY_INDEX: int = 4
const _GEO_SITE_KINDS: Array[String] = ["spirit_vein", "hot_spring", "lava_vent", "beast_lair"]
const _MAX_GEO_CACHE: int = 64
const STAGE_MANIFEST_PATH := "res://assets/map/places/stages/manifest.json"
const _REFUSAL_LOC_OVERRIDES := {
	"ineligible_kind": "gp.refusal.ineligible_terrain",
	"no_eligible_kinds": "gp.refusal.ineligible_terrain",
	"abode_requirements_not_met": "gp.refusal.grade_or_density_low",
}

static var _geo_mutex: Mutex = Mutex.new()
static var _geo_cache: Dictionary = {}
static var _last_geo_gd_id: int = 0
static var _last_geo_idx: Dictionary = {}
static var _last_geo_frozen: bool = false
static var _stage_manifest_loaded: bool = false
static var _stage_manifest_idx: Dictionary = {}
static var _stage_manifest_loader: Callable = Callable()
static var _stage_manifest_path_override: String = ""
static var _disk_gp_cache: Dictionary = {}


## Clears the weak-cached static geography index and stage manifest cache.
static func clear_cache() -> void:
	_geo_mutex.lock()
	_geo_cache.clear()
	_last_geo_gd_id = 0
	_last_geo_idx = {}
	_last_geo_frozen = false
	_stage_manifest_loaded = false
	_stage_manifest_idx.clear()
	_stage_manifest_loader = Callable()
	_stage_manifest_path_override = ""
	_disk_gp_cache.clear()
	_geo_mutex.unlock()


## Sets an injectable stage manifest loader and/or path override for tests.
static func set_stage_manifest_loader(loader: Callable = Callable(), manifest_path: String = "") -> void:
	_geo_mutex.lock()
	_stage_manifest_loader = loader
	_stage_manifest_path_override = manifest_path
	_stage_manifest_loaded = false
	_stage_manifest_idx.clear()
	_geo_mutex.unlock()


## Resets the stage manifest cache and restores default manifest path loading.
static func reset_stage_manifest_cache() -> void:
	set_stage_manifest_loader(Callable(), "")


## Returns the parsed root dictionary of `assets/data/great_projects.json`, or `{}`.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(DATA_FILE) if (gd != null and gd.registry != null and gd.registry.has_file(DATA_FILE)) else {}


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
	out.append_array(rest)
	return out


## Returns the definition dictionary for project kind [param k], or `{}` if unknown.
static func kind_def(gd: GameData, k: String) -> Dictionary:
	var d: Variant = kinds(gd).get(k, null)
	return d as Dictionary if d is Dictionary else {}


## Returns the number of named visual stages `N_k` for project kind [param k].
static func stage_count(gd: GameData, k: String) -> int:
	var st: Variant = kind_def(gd, k).get("stages", null)
	return (st as Array).size() if st is Array else 0


## Alias of [method stage_count].
static func max_stages(gd: GameData, k: String) -> int:
	return stage_count(gd, k)


## Returns true iff project kind [param k] is Upkept.
static func is_upkept(gd: GameData, k: String) -> bool:
	return str(kind_def(gd, k).get("maintenance", "")) == "upkept"


## Returns true iff project kind [param k] is Permanent.
static func is_permanent(gd: GameData, k: String) -> bool:
	return str(kind_def(gd, k).get("maintenance", "")) == "permanent"


## Returns the `starting_projects` array of curated Year-0 landmarks.
static func starting_projects_cfg(gd: GameData) -> Array:
	var sp: Variant = cfg(gd).get("starting_projects", null)
	return sp as Array if sp is Array else []


static func _cfg_or_disk(gd: GameData) -> Dictionary:
	var d: Dictionary = cfg(gd)
	if not d.is_empty():
		return d
	_geo_mutex.lock()
	if _disk_gp_cache.is_empty() and FileAccess.file_exists(_GP_DATA_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_GP_DATA_PATH))
		if parsed is Dictionary:
			_disk_gp_cache = parsed as Dictionary
	var cached: Dictionary = _disk_gp_cache
	_geo_mutex.unlock()
	return cached


static func _norm_lang(locale: String) -> String:
	return locale.strip_edges().to_lower().get_slice("_", 0).get_slice("-", 0)


## Returns the curated `starting_projects` entry for [param continent_id] (matching [param kind] when provided,
## falling back to a kind-less entry only if none specifies [code]kind[/code]), or `{}` if none.
static func starting_project_entry(gd: GameData, continent_id: int, kind: String = "") -> Dictionary:
	if continent_id < 0:
		return {}
	var raw_sp: Variant = _cfg_or_disk(gd).get("starting_projects", null)
	if not (raw_sp is Array):
		return {}
	var want_kind: String = kind.strip_edges()
	var fallback_no_kind: Dictionary = {}
	for raw_e in raw_sp as Array:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		if int(ed.get("continent_id", -1)) != continent_id:
			continue
		var entry_kind: String = str(ed.get("kind", "")).strip_edges()
		if want_kind == "":
			return ed
		if entry_kind == want_kind:
			return ed
		if entry_kind == "" and fallback_no_kind.is_empty():
			fallback_no_kind = ed
	return fallback_no_kind


## Resolves the display name for Great Project [param rec] in [param locale] (`"en"`, `"vi"`, or bilingual when empty),
## preferring optional `custom_name_en` / `custom_name_vi` over the generic project kind name.
static func project_display_name(gd: GameData, rec: Dictionary, locale: String = "") -> String:
	var cid: int = int(rec.get("continent_id", -1))
	var kind: String = str(rec.get("kind", ""))
	var sp: Dictionary = starting_project_entry(gd, cid, kind)
	var c_en: String = str(rec.get("custom_name_en", sp.get("custom_name_en", ""))).strip_edges()
	var c_vi: String = str(rec.get("custom_name_vi", sp.get("custom_name_vi", ""))).strip_edges()
	var lang: String = _norm_lang(locale)
	if c_en != "" or c_vi != "":
		if lang != "":
			var by_lang: Dictionary = {"en": c_en, "vi": c_vi}
			var hit: String = str(by_lang.get(lang, "")).strip_edges()
			if hit != "":
				return hit
			return c_en if c_en != "" else c_vi
		if c_en != "" and c_vi != "":
			return "%s (%s)" % [c_en, c_vi]
		return c_en if c_en != "" else c_vi
	var kd: Dictionary = Dictionary(Dictionary(_cfg_or_disk(gd).get("kinds", {})).get(kind, {}))
	var k_en: String = str(kd.get("name_en", kd.get("name", kind))).strip_edges()
	var k_vi: String = str(kd.get("name_vi", kind)).strip_edges()
	if lang != "":
		var k_by_lang: Dictionary = {"en": k_en, "vi": k_vi}
		var khit: String = str(k_by_lang.get(lang, "")).strip_edges()
		if khit != "":
			return khit
		return k_en if k_en != "" else kind
	if k_en != "" and k_vi != "" and k_en != k_vi:
		return "%s (%s)" % [k_en, k_vi]
	return k_en if k_en != "" else kind


## Resolves the diegetic lore (or kind description fallback) for Great Project [param rec] in [param locale].
static func project_lore(gd: GameData, rec: Dictionary, locale: String = "") -> String:
	var cid: int = int(rec.get("continent_id", -1))
	var kind: String = str(rec.get("kind", ""))
	var sp: Dictionary = starting_project_entry(gd, cid, kind)
	var l_en: String = str(rec.get("lore_en", sp.get("lore_en", ""))).strip_edges()
	var l_vi: String = str(rec.get("lore_vi", sp.get("lore_vi", ""))).strip_edges()
	var lang: String = _norm_lang(locale)
	if l_en != "" or l_vi != "":
		if lang != "":
			var by_lang: Dictionary = {"en": l_en, "vi": l_vi}
			var hit: String = str(by_lang.get(lang, "")).strip_edges()
			if hit != "":
				return hit
		return l_en if l_en != "" else l_vi
	var kd: Dictionary = Dictionary(Dictionary(_cfg_or_disk(gd).get("kinds", {})).get(kind, {}))
	var d_en: String = str(kd.get("desc_en", kd.get("desc", ""))).strip_edges()
	var d_vi: String = str(kd.get("desc_vi", "")).strip_edges()
	if lang != "":
		var d_by_lang: Dictionary = {"en": d_en, "vi": d_vi}
		var dhit: String = str(d_by_lang.get(lang, "")).strip_edges()
		if dhit != "":
			return dhit
	return d_en if d_en != "" else d_vi


## Returns curated Year-0 Wonders anchored to [param sect_key] or [param seat_cid] (sorted by `continent_id`).
static func starting_wonders_for_sect(gd: GameData, sect_key: String, seat_cid: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sk: String = sect_key.strip_edges()
	if sk == "" and seat_cid < 0:
		return out
	var doc: Dictionary = _cfg_or_disk(gd)
	var raw_sp: Variant = doc.get("starting_projects", null)
	if not (raw_sp is Array):
		return out
	var ks: Dictionary = Dictionary(doc.get("kinds", {}))
	for raw_e in raw_sp as Array:
		if not (raw_e is Dictionary):
			continue
		var entry: Dictionary = raw_e as Dictionary
		var cid: int = int(entry.get("continent_id", -1))
		var fkey: String = str(entry.get("founder_sect_key", ""))
		if (sk != "" and fkey == sk) or (seat_cid >= 0 and cid == seat_cid):
			var kind: String = str(entry.get("kind", ""))
			var st_v: Variant = Dictionary(ks.get(kind, {})).get("stages", null)
			var n_k: int = (st_v as Array).size() if st_v is Array else 0
			out.append(
				{
					"continent_id": cid,
					"kind": kind,
					"stage": int(entry.get("stage", 0)),
					"max_stages": n_k,
					"founder_sect_key": fkey,
					"custom_name_en": str(entry.get("custom_name_en", "")),
					"custom_name_vi": str(entry.get("custom_name_vi", "")),
					"lore_en": str(entry.get("lore_en", "")),
					"lore_vi": str(entry.get("lore_vi", "")),
				}
			)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.continent_id) < int(b.continent_id))
	return out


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


## Validates `assets/data/great_projects.json` loaded in [param gd].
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
		for cause in ["beast_tide", "conquest", "war_raid"]:
			if not (p_base_v as Dictionary).has(cause):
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
			for idx in (st_v as Array).size():
				if not ((st_v as Array)[idx] is Dictionary):
					errs.append("great_projects.kinds.%s.stages[%d] must be a Dictionary" % [k, idx])
		var elig_v: Variant = kd.get("eligibility", null)
		if not (elig_v is Dictionary):
			errs.append("great_projects.kinds.%s.eligibility must be a Dictionary" % k)
		elif contains_substring(elig_v, "miasma"):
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
						errs.append(
							"great_projects.place_overrides.%s references unknown kind '%s'" % [str(cid_key), str(rk)]
						)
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
				errs.append(
					"great_projects.starting_projects[%d] stage %d out of [1, %d] for '%s'" % [idx, stg, n_k, sk]
				)
	return errs


## Returns read-only static geography fields for [param place].
static func place_static_geo(gd: GameData, place: Dictionary) -> Dictionary:
	var cid: int = int(place.get("continent_id", -1))
	var sgeo: Dictionary = {}
	if cid >= 0 and gd != null:
		var hit: Variant = geo_index(gd).get("places_by_cid", {}).get(cid, null)
		if hit is Dictionary:
			sgeo = hit as Dictionary
	var tile_vec: Vector2i = parse_tile(place.get("tile", sgeo.get("tile", null)))
	var qi_v: Variant = place.get("qi", null)
	var eff_density: float = (
		LandQi.effective_base_density(place)
		if (place.has("density") or (qi_v is Dictionary and (qi_v as Dictionary).has("land_density")))
		else float(sgeo.get("density", 0.0)) * LandQi.divine_mult(place)
	)
	return {
		"biome": str(place.get("biome", sgeo.get("biome", ""))),
		"elevation_km": float(place.get("elevation_km", sgeo.get("elevation_km", 0.0))),
		"port": bool(place.get("port", sgeo.get("port", false))),
		"coast": bool(place.get("coast", sgeo.get("coast", false))),
		"river": bool(place.get("river", sgeo.get("river", false))),
		"density": eff_density,
		"tile": tile_vec,
		"has_tile": tile_vec.x >= 0 and tile_vec.y >= 0,
		"in_continent": not sgeo.is_empty(),
	}


## Returns read-only static geography fields for [param province].
static func province_static_geo(gd: GameData, province: Dictionary) -> Dictionary:
	var sgeo: Dictionary = {}
	if not province.is_empty() and gd != null:
		var idx: Dictionary = geo_index(gd)
		var pid_num: int = province_num_id(str(province.get("id", "")))
		var hit: Variant = idx.get("provs_by_id", {}).get(pid_num, null) if pid_num >= 0 else null
		if hit is Dictionary:
			sgeo = hit as Dictionary
		if sgeo.is_empty():
			var pkey: String = str(province.get("key", ""))
			var khit: Variant = idx.get("provs_by_key", {}).get(pkey, null) if pkey != "" else null
			if khit is Dictionary:
				sgeo = khit as Dictionary
	var land_v: Variant = province.get("land", sgeo.get("land", {}))
	return {
		"land": land_v as Dictionary if land_v is Dictionary else {},
		"elev_max": float(province.get("elev_max", sgeo.get("elev_max", 0.0))),
		"river_tiles": int(province.get("river_tiles", sgeo.get("river_tiles", 0))),
		"coast": bool(province.get("coast", sgeo.get("coast", false))),
	}


## Helper `geo_index` for [GreatProjects] catalogue and eligibility.
static func geo_index(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null:
		return {}
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_geo_mutex.lock()
	if (
		gid == _last_geo_gd_id
		and _last_geo_frozen
		and is_frz
		and not _last_geo_idx.is_empty()
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
	):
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
			var tv: Vector2i = parse_tile(p.get("tile", null))
			var pk: String = str(p.get("kind", ""))
			places_by_cid[cid] = {
				"biome": str(p.get("biome", "")),
				"elevation_km": float(p.get("elevation_km", 0.0)),
				"port": bool(p.get("port", false)),
				"coast": bool(p.get("coast", false)),
				"river": bool(p.get("river", false)),
				"density": LandQi.effective_base_density(p) if p.has("density") else 0.0,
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
		"site_tiles": site_tiles
	}


## Returns the Great Project record anchored at [param place_id], or `{}` if none exists.
static func place_record(db: WorldDB, place_id: String) -> Dictionary:
	return {} if (db == null or place_id == "") else db.get_record(TABLE, place_id)


## Alias of [method place_record].
static func record_for_place(db: WorldDB, place_id: String) -> Dictionary:
	return place_record(db, place_id)


## Returns true when [param rec] occupies a place's dedicated monument slot.
static func is_occupied(rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	return (
		str(rec.get("standing_state", STANDING_UNBUILT)) != STANDING_UNBUILT
		or int(rec.get("stage", 0)) > 0
		or str(rec.get("work_phase", PHASE_IDLE)) != PHASE_IDLE
		or int(rec.get("pool_lt", 0)) > 0
	)


## Returns all records in `db.all("great_projects")` sorted deterministically by ascending `continent_id`.
static func sorted_records(db: WorldDB) -> Array:
	if db == null:
		return []
	var list: Array = db.all(TABLE).duplicate()
	list.sort_custom(compare_records)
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


## Returns true iff any Great Project in [param province_id] (excluding [param exclude_place_id]) has `work_phase != "idle"`.
static func has_active_work_in_province(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	if db == null or province_id == "":
		return false
	for rec_v in db.all(TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != province_id:
			continue
		if exclude_place_id != "" and str(rec.get("place_id", rec.get("id", ""))) == exclude_place_id:
			continue
		if str(rec.get("work_phase", PHASE_IDLE)) != PHASE_IDLE:
			return true
	return false


## Alias of [method has_active_work_in_province].
static func province_has_active_work(db: WorldDB, province_id: String, exclude_place_id: String = "") -> bool:
	return has_active_work_in_province(db, province_id, exclude_place_id)


static func _parse_int(v: Variant, fallback: int) -> int:
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return int(v)
	if v is String and (v as String).is_valid_int():
		return (v as String).to_int()
	return fallback


## Builds a canonical orthogonal Great Project record (`great-projects.md` Rule 14).
static func make_record(
	place_id: String, continent_id: int, province_id: String, kind: String, stage: int = 0, opts: Dictionary = {}
) -> Dictionary:
	var stg: int = maxi(0, stage)
	var rec: Dictionary = {
		"id": place_id,
		"place_id": place_id,
		"continent_id": continent_id,
		"province_id": province_id,
		"kind": kind,
		"stage": stg,
		"refinement": opts.get("refinement", 0),
		"standing_state": opts.get("standing_state", STANDING_INTACT if stg >= 1 else STANDING_UNBUILT),
		"work_phase": opts.get("work_phase", PHASE_IDLE),
		"work_mode": opts.get("work_mode", MODE_NONE),
		"damaged_stage": opts.get("damaged_stage", 0),
		"target_cost": opts.get("target_cost", 0),
		"pool_lt": opts.get("pool_lt", 0),
		"player_pledged_stage": opts.get("player_pledged_stage", 0),
		"seasons_left": opts.get("seasons_left", 0),
		"unpaid_seasons": opts.get("unpaid_seasons", 0),
		"patron_ids": opts.get("patron_ids", {}),
		"pledges_total": opts.get("pledges_total", {}),
		"owner_player_id": opts.get("owner_player_id", ""),
		"founder_sect_id": opts.get("founder_sect_id", ""),
		"completed_year": opts.get("completed_year", 0),
	}
	for ck in _CUSTOM_TEXT_FIELDS:
		if opts.has(ck):
			var cv: String = str(opts[ck]).strip_edges()
			if cv != "":
				rec[ck] = cv
	return normalize_record(rec)


## Idempotently coerces a Great Project record's fields back to canonical types (`ADR-0011`).
static func normalize_record(rec: Dictionary) -> Dictionary:
	var pid: String = str(rec.get("place_id", rec.get("id", "")))
	rec["id"] = pid
	rec["place_id"] = pid
	for k in _INT_RECORD_FIELDS:
		var def_v: int = -1 if k == "continent_id" else 0
		var v: int = _parse_int(rec.get(k, null), def_v) if rec.has(k) else def_v
		rec[k] = v if k == "continent_id" else maxi(0, v)
	for sk in ["province_id", "kind", "owner_player_id", "founder_sect_id"]:
		rec[sk] = str(rec.get(sk, ""))
	var def_ss: String = STANDING_INTACT if int(rec["stage"]) >= 1 else STANDING_UNBUILT
	var ss: String = str(rec.get("standing_state", def_ss))
	rec["standing_state"] = ss if _VALID_STANDING.has(ss) else def_ss
	var wp: String = str(rec.get("work_phase", PHASE_IDLE))
	rec["work_phase"] = wp if _VALID_PHASES.has(wp) else PHASE_IDLE
	var wm: String = str(rec.get("work_mode", MODE_NONE))
	rec["work_mode"] = wm if _VALID_MODES.has(wm) else MODE_NONE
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
			var oi: int = _parse_int(rec[ok], 0)
			if oi == 0:
				rec.erase(ok)
			else:
				rec[ok] = oi
	for ck in _CUSTOM_TEXT_FIELDS:
		if rec.has(ck):
			var cv: String = str(rec[ck]).strip_edges()
			if cv == "":
				rec.erase(ck)
			else:
				rec[ck] = cv
	return rec


## Idempotently ensures additive `gp_st_season` and `gp_st_raw_used` exist on a player `"people"` record.
static func ensure_player_gp_fields(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var s_v: Variant = rec.get("gp_st_season", -1)
	rec["gp_st_season"] = int(s_v) if typeof(s_v) in [TYPE_INT, TYPE_FLOAT] else -1
	var clean: Dictionary = {}
	var raw_u: Variant = rec.get("gp_st_raw_used", null)
	if raw_u is Dictionary:
		for k in (raw_u as Dictionary).keys():
			var ks: String = str(k)
			var uv: Variant = (raw_u as Dictionary)[k]
			if ks != "" and typeof(uv) in [TYPE_INT, TYPE_FLOAT]:
				clean[ks] = maxi(0, int(uv))
	rec["gp_st_raw_used"] = clean


## Evaluates all eligible Great Project kinds for [param place_or_id].
static func eligible_kinds(
	gd: GameData, db: WorldDB, place_or_id: Variant, province_or_id: Variant = null, opts: Dictionary = {}
) -> Array[String]:
	var out: Array[String] = []
	if gd == null:
		return out
	var place: Dictionary = resolve_place(db, place_or_id)
	if place.is_empty():
		return out
	var province: Dictionary = resolve_province(db, place, province_or_id)
	var override_set: Dictionary = {}
	for ok in place_overrides_for(gd, int(place.get("continent_id", -1))):
		override_set[ok] = true
	for k in kind_order(gd):
		if override_set.has(k) or matches_kind_predicate(gd, db, place, province, kind_def(gd, k), opts):
			out.append(k)
	return out


## Evaluates strictly whether [param place_or_id] satisfies the Rule 3 predicate for [param kind].
static func is_kind_eligible_by_predicate(
	gd: GameData, db: WorldDB, place_or_id: Variant, kind: String, province_or_id: Variant = null, opts: Dictionary = {}
) -> bool:
	if gd == null or kind == "":
		return false
	var kd: Dictionary = kind_def(gd, kind)
	var place: Dictionary = resolve_place(db, place_or_id)
	if kd.is_empty() or place.is_empty():
		return false
	return matches_kind_predicate(gd, db, place, resolve_province(db, place, province_or_id), kd, opts)


## Checks dedicated monument slot availability & province concurrency.
static func can_host_project(
	gd: GameData,
	db: WorldDB,
	place_or_id: Variant,
	kind: String = "",
	check_province_work: bool = true,
	opts: Dictionary = {}
) -> Dictionary:
	var place: Dictionary = resolve_place(db, place_or_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place"}
	var place_id: String = str(place.get("id", ""))
	var province: Dictionary = resolve_province(db, place, null)
	var province_id: String = str(province.get("id", place.get("province_id", "")))
	if db != null and place_id != "" and is_occupied(place_record(db, place_id)):
		return {"ok": false, "reason": "place_has_project"}
	if (
		check_province_work
		and db != null
		and province_id != ""
		and has_active_work_in_province(db, province_id, place_id)
	):
		return {"ok": false, "reason": "province_project_busy"}
	var elig: Array[String] = eligible_kinds(gd, db, place, province, opts)
	if kind != "" and not elig.has(kind):
		return {"ok": false, "reason": "ineligible_kind"}
	if kind == "" and elig.is_empty():
		return {"ok": false, "reason": "no_eligible_kinds"}
	return {"ok": true, "reason": ""}


## Deterministically seeds the curated Year-0 `starting_projects` into `db`'s `"great_projects"` table.
static func init_starting_projects(gd: GameData, db: WorldDB) -> int:
	if gd == null or db == null:
		return 0
	var raw_list: Array = starting_projects_cfg(gd)
	if raw_list.is_empty():
		return 0
	var place_by_cid: Dictionary = {}
	for p_v in db.all("places"):
		if p_v is Dictionary and (p_v as Dictionary).has("continent_id"):
			place_by_cid[int((p_v as Dictionary)["continent_id"])] = p_v
	var sect_by_key: Dictionary = {}
	for s_v in db.all("sects"):
		if s_v is Dictionary:
			var skey: String = str((s_v as Dictionary).get("key", ""))
			if skey != "":
				sect_by_key[skey] = str((s_v as Dictionary).get("id", ""))
	var start_year: int = (
		int(gd.file("world_history").get("start_year", 1200))
		if (gd.registry != null and gd.registry.has_file("world_history"))
		else 1200
	)
	var entries: Array = raw_list.duplicate()
	entries.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			return (
				int((a as Dictionary).get("continent_id", -1) if a is Dictionary else -1)
				< int((b as Dictionary).get("continent_id", -1) if b is Dictionary else -1)
			)
	)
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
			push_warning(
				"GreatProjects.init_starting_projects: invalid entry cid=%d kind='%s' stage=%d" % [cid, kind, stage]
			)
			continue
		var place_v: Variant = place_by_cid.get(cid, null)
		if not (place_v is Dictionary):
			push_warning("GreatProjects.init_starting_projects: missing place for continent_id=%d" % cid)
			continue
		var place: Dictionary = place_v as Dictionary
		var place_id: String = str(place.get("id", ""))
		if place_id == "":
			continue
		var founder_key: String = str(entry.get("founder_sect_key", ""))
		var founder_sect_id: String = str(sect_by_key.get(founder_key, "")) if founder_key != "" else ""
		var rec_opts: Dictionary = {
			"standing_state": STANDING_INTACT,
			"work_phase": PHASE_IDLE,
			"work_mode": MODE_NONE,
			"founder_sect_id": founder_sect_id,
			"completed_year": int(entry.get("completed_year", start_year if stage >= n_k else 0)),
		}
		for ck in _CUSTOM_TEXT_FIELDS:
			if entry.has(ck):
				var cv: String = str(entry[ck]).strip_edges()
				if cv != "":
					rec_opts[ck] = cv
		(
			db
			. put(
				TABLE,
				make_record(
					place_id,
					cid,
					str(place.get("province_id", "")),
					kind,
					stage,
					rec_opts
				)
			)
		)
		created += 1
	return created


## Deterministic half-up integer rounding.
static func round_half_up(x: float) -> int:
	return int(floor(x + 0.5 + 1e-6))


## Returns the configured 64-bit integer overflow pre-clamp guard (`cost_int_guard`, default `10^15`).
static func cost_int_guard(gd: GameData) -> int:
	return DEFAULT_COST_INT_GUARD if gd == null else int(constants(gd).get("cost_int_guard", DEFAULT_COST_INT_GUARD))


## Unified exact integer cash vs in-kind split (`cash + kind == amt`).
static func split_cash_kind(amt: int, goods_frac: float = 0.5) -> Dictionary:
	if amt <= 0:
		return {"cash": 0, "kind": 0}
	var cash_amt: int = clampi(round_half_up(float(amt) * clampf(1.0 - goods_frac, 0.0, 1.0)), 0, amt)
	return {"cash": cash_amt, "kind": amt - cash_amt}


## Helper `clamp_cost_int` for [GreatProjects] catalogue and eligibility.
static func clamp_cost_int(raw: float, guard: int) -> int:
	if is_nan(raw) or is_inf(raw) or raw >= float(guard):
		return guard
	return 0 if raw <= 0.0 else mini(guard, round_half_up(raw))


## Deterministic monument owner resolution (`""`, `"player:<id>"`, or active sect id).
static func gp_holder(db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}) -> String:
	if place.is_empty():
		return ""
	var pid: String = str(place.get("id", ""))
	var rec: Dictionary = record if (not record.is_empty() or db == null or pid == "") else place_record(db, pid)
	var owner_pid: String = str(rec.get("owner_player_id", ""))
	if owner_pid != "" and str(place.get("sect_id", "")) == "":
		return "player:" + owner_pid
	var prov: Dictionary = province if (not province.is_empty() or db == null) else resolve_province(db, place, null)
	if (
		(str(prov.get("kind", "")) == "wilderness" and str(place.get("holder", "")) == "")
		or db == null
		or prov.is_empty()
	):
		return ""
	var payer_id: String = ProvinceBuildings.payer(db, prov)
	if payer_id == "":
		return ""
	var s: Dictionary = db.peek_record("sects", payer_id)
	return "" if (not s.is_empty() and str(s.get("status", "active")) != "active") else payer_id


## Classifies a resolved [method gp_holder] string into `"unheld"`, `"player"`, or `"sect"`.
static func holder_kind(holder_id: String) -> String:
	return "unheld" if holder_id == "" else ("player" if holder_id.begins_with("player:") else "sect")


## Returns the holder sect's `Institutions` level.
static func institutions_level(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	if sect.is_empty():
		return 0.0
	var inv_v: Variant = sect.get("invested", null)
	if (
		str(sect.get("kind", "")) == "great"
		and inv_v is Dictionary
		and not (inv_v as Dictionary).is_empty()
		and gd != null
		and db != null
		and gd.registry != null
		and gd.registry.has_file("sects_members")
	):
		return SectEconomy.effective_level(gd, db, sect, "institutions")
	return float(Dictionary(sect.get("levels", {})).get("institutions", 0.0))


## Computes `free_lvl = ceil(I_holder / 2)` for a sect's `Institutions` level.
static func free_level_from_institutions(i_lvl: float) -> int:
	return maxi(0, int(ceil(maxf(0.0, i_lvl) * 0.5 - 1e-9)))


## Resolves `free_lvl` for [param place].
static func free_level_for(
	gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary = {}, record: Dictionary = {}
) -> int:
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
			g = CaveAbode.grade_of(CaveAbode.home_rec(qi, owner_id))
			if g <= 0:
				var raw_ab: Variant = qi.get("abode", null)
				if raw_ab is Dictionary and str((raw_ab as Dictionary).get("owner", "")) == owner_id:
					g = CaveAbode.grade_of(raw_ab as Dictionary)
		return maxi(1, g) + int(c.get("abode_free_level_offset", 2))
	var sect: Dictionary = db.peek_record("sects", holder) if db != null else {}
	return 0 if sect.is_empty() else free_level_from_institutions(institutions_level(gd, db, sect))


## Returns effective standing stage (`0` when unbuilt/unpaid, `stage - 1` when damaged, `stage` when intact).
static func effective_stage(rec: Dictionary) -> int:
	if rec.is_empty():
		return 0
	var st: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var s: int = int(rec.get("stage", 0))
	if st == STANDING_UNBUILT or st == STANDING_UNPAID or s <= 0:
		return 0
	return maxi(0, s - 1) if st == STANDING_DAMAGED else s


## Returns effective refinement tier (`0` unless `"intact"` at `stage >= N_k`).
static func effective_refinement(gd: GameData, rec: Dictionary) -> int:
	if rec.is_empty() or str(rec.get("standing_state", STANDING_UNBUILT)) != STANDING_INTACT:
		return 0
	var n_k: int = stage_count(gd, str(rec.get("kind", "")))
	return 0 if (n_k <= 0 or int(rec.get("stage", 0)) < n_k) else maxi(0, int(rec.get("refinement", 0)))


## True iff [param rec] is `"intact"` and has completed all `N_k` named stages.
static func is_complete_active(gd: GameData, rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	var n_k: int = stage_count(gd, str(rec.get("kind", "")))
	return (
		n_k > 0 and str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_INTACT and effective_stage(rec) >= n_k
	)


## Alias of [method is_complete_active].
static func is_perk_active(gd: GameData, rec: Dictionary) -> bool:
	return is_complete_active(gd, rec)


## Returns unsurcharged IEEE-754 float64 `base_cost(k, e)` for step [param e].
static func base_cost(gd: GameData, k: String, e: int) -> float:
	if gd == null or e < 1:
		return 0.0
	var kd: Dictionary = kind_def(gd, k)
	var c0: float = float(kd.get("c0", 0))
	var n_k: int = stage_count(gd, k)
	if kd.is_empty() or c0 <= 0.0 or n_k <= 0:
		return 0.0
	var c: Dictionary = constants(gd)
	var g_s: float = float(kd.get("g_stage", c.get("g_stage", 2.2)))
	if e <= n_k:
		return c0 * pow(g_s, float(e - 1))
	return c0 * pow(g_s, float(n_k - 1)) * pow(float(c.get("g_refine", 2.5)), float(e - n_k))


## Formula F1: surcharged cost of step [param e] at [param free_lvl], pre-clamped against `cost_int_guard`.
static func stage_cost(gd: GameData, k: String, e: int, free_lvl: int) -> int:
	var bc: float = base_cost(gd, k, e)
	if bc <= 0.0:
		return 0
	var guard: int = cost_int_guard(gd)
	if is_nan(bc) or is_inf(bc) or bc >= float(guard):
		return guard
	var over: int = maxi(0, e - free_lvl)
	var sur: float = 1.0 if over == 0 else pow(float(constants(gd).get("track_surcharge", 2.0)), float(over))
	return clamp_cost_int(bc * sur, guard)


## Formula F1: construction duration in seasons for step [param e].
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


## Cumulative unsurcharged `C_base(k, s, R)` in float64.
static func cumulative_base_cost(gd: GameData, k: String, s: int, r: int = 0) -> float:
	if gd == null or s <= 0:
		return 0.0
	var n_k: int = stage_count(gd, k)
	if n_k <= 0:
		return 0.0
	var u_gp: float = maxf(float(constants(gd).get("u_gp", 0.005)), 1e-12)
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


## Formula F2: sect-held seasonal upkeep in spirit stones.
static func upkeep_season(gd: GameData, k: String, s: int, r: int = 0) -> int:
	if gd == null or s <= 0 or not is_upkept(gd, k):
		return 0
	return clamp_cost_int(
		float(constants(gd).get("u_gp", 0.005)) * cumulative_base_cost(gd, k, s, r), cost_int_guard(gd)
	)


## Formula F2: Phase-2 Player Own Ground seasonal upkeep with Earth purity `tho_cut`.
static func upkeep_player_ground(gd: GameData, k: String, s: int, r: int, tho_purity: float) -> int:
	if gd == null or s <= 0 or not is_upkept(gd, k):
		return 0
	var raw_upkeep: float = float(constants(gd).get("u_gp", 0.005)) * cumulative_base_cost(gd, k, s, r)
	var tho_per: float = (
		float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004))
		if (gd.registry != null and gd.registry.has_file(MapWorks.DATA_FILE))
		else 0.004
	)
	var raw_pg: float = raw_upkeep * (1.0 - clampf(tho_purity * tho_per, 0.0, 0.9))
	var guard: int = cost_int_guard(gd)
	if is_nan(raw_pg) or is_inf(raw_pg) or raw_pg >= float(guard):
		return guard
	return maxi(1, mini(guard, int(ceil(snappedf(raw_pg, 0.000001)))))


## Returns `{sect_id: [[rec, total_amt, cash_amt, kind_amt], ...]}` sparsely over `great_projects`.
static func upkeep_bills_by_sect(gd: GameData, db: WorldDB, goods_frac: float = 0.5) -> Dictionary:
	var out: Dictionary = {}
	if gd == null or db == null or db.count(TABLE) == 0:
		return out
	for rec_v in sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var stg: int = int(rec.get("stage", 0))
		var kind: String = str(rec.get("kind", ""))
		if stg <= 0 or str(rec.get("standing_state", STANDING_UNBUILT)) == STANDING_UNBUILT or not is_upkept(gd, kind):
			continue
		var place: Dictionary = db.peek_record("places", str(rec.get("place_id", rec.get("id", ""))))
		if place.is_empty():
			continue
		var vid: String = str(rec.get("province_id", place.get("province_id", "")))
		var holder: String = gp_holder(db, place, db.peek_record(Provinces.TABLE, vid) if vid != "" else {}, rec)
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


## Helper `record_region_id` for [GreatProjects] catalogue and eligibility.
static func record_region_id(db: WorldDB, rec: Dictionary) -> String:
	if db == null or rec.is_empty():
		return ""
	var pid: String = str(rec.get("place_id", ""))
	if pid != "":
		var r_p: String = str(db.peek_record("places", pid).get("region_id", ""))
		if r_p != "":
			return r_p
	var vid: String = str(rec.get("province_id", ""))
	return str(db.peek_record(Provinces.TABLE, vid).get("region_id", "")) if vid != "" else ""


## Helper `matches_kind_predicate` for [GreatProjects] catalogue and eligibility.
static func matches_kind_predicate(
	gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary, kd: Dictionary, opts: Dictionary
) -> bool:
	if kd.is_empty():
		return false
	var elig_v: Variant = kd.get("eligibility", null)
	if not (elig_v is Dictionary):
		return false
	var elig: Dictionary = elig_v as Dictionary
	var pkind: String = str(place.get("kind", ""))
	var always_v: Variant = elig.get("always_place_kinds", null)
	if always_v is Array and str_array_has(always_v as Array, pkind):
		return true
	var allowed_v: Variant = elig.get("place_kinds", null)
	if allowed_v is Array and not (allowed_v as Array).is_empty() and not str_array_has(allowed_v as Array, pkind):
		return false
	if bool(elig.get("require_market", false)):
		var is_mkt: bool = (
			bool(place["market"])
			if place.has("market")
			else (
				bool(
					Dictionary(gd.file("world_generation").get("continent", {}).get("kinds", {}).get(pkind, {})).get(
						"market", false
					)
				)
				if (gd != null and gd.registry != null and gd.registry.has_file("world_generation"))
				else false
			)
		)
		if not is_mkt:
			return false
	var any_v: Variant = elig.get("any_of", null)
	if not (any_v is Array) or (any_v as Array).is_empty():
		return true
	var pgeo: Dictionary = place_static_geo(gd, place)
	var vgeo: Dictionary = province_static_geo(gd, province)
	for raw_clause in any_v as Array:
		if (
			raw_clause is Dictionary
			and eval_clause(gd, db, place, province, pgeo, vgeo, raw_clause as Dictionary, opts)
		):
			return true
	return false


## Helper `eval_clause` for [GreatProjects] catalogue and eligibility.
static func eval_clause(
	gd: GameData,
	db: WorldDB,
	place: Dictionary,
	province: Dictionary,
	pgeo: Dictionary,
	vgeo: Dictionary,
	clause: Dictionary,
	opts: Dictionary
) -> bool:
	if clause.has("place_kind_in"):
		return str_array_has(clause["place_kind_in"] as Array, str(place.get("kind", "")))
	if clause.has("place_biome_in"):
		var b_norm: String = norm_biome(str(pgeo.get("biome", "")))
		for raw_b in clause["place_biome_in"] as Array:
			if norm_biome(str(raw_b)) == b_norm:
				return true
		return false
	if clause.has("place_flag"):
		var fl: String = str(clause["place_flag"])
		return bool(place.get("famous", false)) if fl == "famous" else bool(pgeo.get(fl, place.get(fl, false)))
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
		return province_contains_any_kind(db, province, clause["province_has_place_kind"] as Array)
	if clause.has("max_tile_dist_to_kinds"):
		return (
			min_tile_dist_to_kinds(gd, db, pgeo, clause["max_tile_dist_to_kinds"] as Array)
			<= float(clause.get("max_tile_dist", 0.0)) + 1e-9
		)
	if bool(clause.get("province_borders_foreign_great_sect", false)):
		return province_borders_foreign_great_sect(db, province)
	if clause.has("holder_specialty_in"):
		var spec: String = holder_specialty(db, place, province)
		return spec != "" and str_array_has(clause["holder_specialty_in"] as Array, spec)
	if bool(clause.get("phase2_own_ground_blessed_peak", false)):
		if not bool(opts.get("phase2_own_ground", false)):
			return false
		if bool(opts.get("blessed_peak", false)):
			return true
		var qi_v: Variant = place.get("qi", null)
		if qi_v is Dictionary and (qi_v as Dictionary).get("layer3", null) is Array:
			for item in (qi_v as Dictionary)["layer3"] as Array:
				if item is Dictionary and bool((item as Dictionary).get("active", false)):
					return true
		return false
	return false


## Helper `province_contains_any_kind` for [GreatProjects] catalogue and eligibility.
static func province_contains_any_kind(db: WorldDB, province: Dictionary, target_kinds: Array) -> bool:
	if db == null or province.is_empty() or not (province.get("places", null) is Array):
		return false
	for raw_pid in province["places"] as Array:
		var p: Dictionary = db.peek_record("places", str(raw_pid))
		if not p.is_empty() and str_array_has(target_kinds, str(p.get("kind", ""))):
			return true
	return false


## Helper `min_tile_dist_to_kinds` for [GreatProjects] catalogue and eligibility.
static func min_tile_dist_to_kinds(gd: GameData, db: WorldDB, pgeo: Dictionary, target_kinds: Array) -> float:
	if not bool(pgeo.get("has_tile", false)):
		return INF
	var origin: Vector2i = pgeo["tile"] as Vector2i
	var ox: float = float(origin.x)
	var oy: float = float(origin.y)
	var best_sq: float = INF
	if bool(pgeo.get("in_continent", false)) and gd != null:
		var st_map: Dictionary = geo_index(gd).get("site_tiles", {})
		for raw_tk in target_kinds:
			var pts_v: Variant = st_map.get(str(raw_tk), null)
			if pts_v is PackedVector2Array:
				for pt in pts_v as PackedVector2Array:
					var d2: float = (ox - pt.x) * (ox - pt.x) + (oy - pt.y) * (oy - pt.y)
					if d2 < best_sq:
						best_sq = d2
	elif db != null:
		for p_v in db.all("places"):
			if not (p_v is Dictionary):
				continue
			var q: Dictionary = p_v as Dictionary
			if not str_array_has(target_kinds, str(q.get("kind", ""))):
				continue
			var qt: Vector2i = parse_tile(q.get("tile", null))
			if qt.x < 0 or qt.y < 0:
				continue
			var d2: float = (ox - float(qt.x)) * (ox - float(qt.x)) + (oy - float(qt.y)) * (oy - float(qt.y))
			if d2 < best_sq:
				best_sq = d2
	return sqrt(best_sq) if best_sq < INF else INF


## Helper `province_borders_foreign_great_sect` for [GreatProjects] catalogue and eligibility.
static func province_borders_foreign_great_sect(db: WorldDB, province: Dictionary) -> bool:
	if db == null or province.is_empty():
		return false
	var my_holder: String = region_holder(db, str(province.get("region_id", "")))
	if my_holder == "" or not (province.get("neighbours", null) is Array):
		return false
	for raw_nb in province["neighbours"] as Array:
		var nb_vid: String = (
			str((raw_nb as Dictionary).get("province", ""))
			if raw_nb is Dictionary
			else (str(raw_nb) if raw_nb is String else "")
		)
		if nb_vid == "":
			continue
		var nb_v: Dictionary = db.peek_record("provinces", nb_vid)
		if nb_v.is_empty():
			continue
		var nb_holder: String = region_holder(db, str(nb_v.get("region_id", "")))
		if nb_holder != "" and nb_holder != my_holder:
			return true
	return false


## Helper `region_holder` for [GreatProjects] catalogue and eligibility.
static func region_holder(db: WorldDB, region_id: String) -> String:
	return "" if (db == null or region_id == "") else str(db.peek_record("regions", region_id).get("holder", ""))


## Helper `holder_specialty` for [GreatProjects] catalogue and eligibility.
static func holder_specialty(db: WorldDB, place: Dictionary, province: Dictionary) -> String:
	if db == null:
		return ""
	var cand_ids: Array[String] = []
	for cid in [
		str(place.get("sect_id", "")),
		str(place.get("holder", "")),
		ProvinceBuildings.payer(db, province) if not province.is_empty() else ""
	]:
		if cid != "" and not cand_ids.has(cid):
			cand_ids.append(cid)
	for cid in cand_ids:
		var spec: String = str(db.peek_record("sects", cid).get("specialty", ""))
		if spec != "":
			return spec
	return ""


## Helper `resolve_place` for [GreatProjects] catalogue and eligibility.
static func resolve_place(db: WorldDB, place_or_id: Variant) -> Dictionary:
	if place_or_id is Dictionary:
		return place_or_id as Dictionary
	return db.get_record("places", str(place_or_id)) if (place_or_id is String and db != null) else {}


## Helper `resolve_province` for [GreatProjects] catalogue and eligibility.
static func resolve_province(db: WorldDB, place: Dictionary, province_or_id: Variant) -> Dictionary:
	if province_or_id is Dictionary and not (province_or_id as Dictionary).is_empty():
		return province_or_id as Dictionary
	if db == null:
		return {}
	if province_or_id is String and str(province_or_id) != "":
		return db.get_record("provinces", str(province_or_id))
	var vid: String = str(place.get("province_id", ""))
	return db.get_record("provinces", vid) if vid != "" else {}


## Helper `compare_records` for [GreatProjects] catalogue and eligibility.
static func compare_records(a: Variant, b: Variant) -> bool:
	var da: Dictionary = a as Dictionary if a is Dictionary else {}
	var db_r: Dictionary = b as Dictionary if b is Dictionary else {}
	var ca: int = int(da.get("continent_id", -1))
	var cb: int = int(db_r.get("continent_id", -1))
	if (ca >= 0) != (cb >= 0):
		return ca >= 0
	if ca >= 0 and ca != cb:
		return ca < cb
	return str(da.get("place_id", da.get("id", ""))) < str(db_r.get("place_id", db_r.get("id", "")))


## Helper `province_num_id` for [GreatProjects] catalogue and eligibility.
static func province_num_id(vid: String) -> int:
	if vid.begins_with("v") and vid.substr(1).is_valid_int():
		return vid.substr(1).to_int()
	return vid.to_int() if vid.is_valid_int() else -1


## Helper `parse_tile` for [GreatProjects] catalogue and eligibility.
static func parse_tile(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int((v as Array)[0]), int((v as Array)[1]))
	return Vector2i(-1, -1)


## Helper `norm_biome` for [GreatProjects] catalogue and eligibility.
static func norm_biome(b: String) -> String:
	return b.strip_edges().to_lower().replace("_", " ")


## Helper `str_array_has` for [GreatProjects] catalogue and eligibility.
static func str_array_has(arr: Array, target: String) -> bool:
	for item in arr:
		if str(item) == target:
			return true
	return false


## Helper `contains_substring` for [GreatProjects] catalogue and eligibility.
static func contains_substring(v: Variant, needle: String) -> bool:
	if v is String:
		return (v as String).to_lower().contains(needle)
	if v is Array:
		for item in v as Array:
			if contains_substring(item, needle):
				return true
	elif v is Dictionary:
		for k in (v as Dictionary).keys():
			if str(k).to_lower().contains(needle) or contains_substring((v as Dictionary)[k], needle):
				return true
	return false


## Maps a backend Great Projects refusal code to its canonical Tier-1 `gp.refusal.*` key.
static func refusal_loc_key(reason: String) -> String:
	var r: String = reason.strip_edges()
	if r == "" or r.begins_with("gp.refusal."):
		return r
	return str(_REFUSAL_LOC_OVERRIDES.get(r, "gp.refusal." + r))


## Loads `assets/map/places/stages/manifest.json` once into a read-only cache indexed by `"<cid>:<kind>:<stage>"`.
static func stage_manifest_entry(continent_id: int, kind: String, stage: int) -> Dictionary:
	if continent_id < 0 or kind == "" or stage <= 0:
		return {}
	_ensure_stage_manifest_loaded()
	_geo_mutex.lock()
	var hit: Variant = _stage_manifest_idx.get("%d:%s:%d" % [continent_id, kind, stage], null)
	_geo_mutex.unlock()
	return (hit as Dictionary).duplicate(true) if hit is Dictionary else {}


## Resolves near-map stage sprite metadata `{stage_sprite_key, has_custom_stage_art, tile, size_tiles}`.
static func stage_sprite_info(rec: Dictionary, place: Dictionary = {}) -> Dictionary:
	var fallback_tile: Array = []
	var pt: Variant = place.get("tile", null)
	if pt is Array and (pt as Array).size() >= 2:
		fallback_tile = [int((pt as Array)[0]), int((pt as Array)[1])]
	elif pt is Vector2i:
		fallback_tile = [int((pt as Vector2i).x), int((pt as Vector2i).y)]
	if rec.is_empty():
		return {"stage_sprite_key": "", "has_custom_stage_art": false, "tile": fallback_tile, "size_tiles": 0.0}
	var st: String = str(rec.get("standing_state", STANDING_UNBUILT))
	var stg: int = int(rec.get("stage", 0))
	var display_stage: int = (
		stg if (st == STANDING_INTACT or st == STANDING_UNPAID) else (maxi(0, stg - 1) if st == STANDING_DAMAGED else 0)
	)
	var entry: Dictionary = stage_manifest_entry(
		int(rec.get("continent_id", place.get("continent_id", -1))), str(rec.get("kind", "")), display_stage
	)
	if not entry.is_empty():
		var f: String = str(entry.get("file", ""))
		return {
			"stage_sprite_key": f,
			"has_custom_stage_art": f != "",
			"tile": Array(entry.get("tile", fallback_tile)).duplicate(),
			"size_tiles": float(entry.get("size_tiles", 0.0))
		}
	return {"stage_sprite_key": "", "has_custom_stage_art": false, "tile": fallback_tile, "size_tiles": 0.0}


static func _ensure_stage_manifest_loaded(manifest_loader: Callable = Callable(), manifest_path: String = "") -> void:
	var has_explicit: bool = manifest_loader.is_valid() or manifest_path != ""
	_geo_mutex.lock()
	if _stage_manifest_loaded and not has_explicit:
		_geo_mutex.unlock()
		return
	var eff_loader: Callable = manifest_loader if manifest_loader.is_valid() else _stage_manifest_loader
	var eff_path: String = (
		manifest_path
		if manifest_path != ""
		else (_stage_manifest_path_override if _stage_manifest_path_override != "" else STAGE_MANIFEST_PATH)
	)
	_geo_mutex.unlock()
	var parsed: Variant = null
	if eff_loader.is_valid():
		var loaded_v: Variant = eff_loader.call(eff_path)
		parsed = (
			loaded_v
			if loaded_v is Dictionary
			else (
				JSON.parse_string(loaded_v as String) if (loaded_v is String and (loaded_v as String) != "") else null
			)
		)
	elif eff_path != "" and FileAccess.file_exists(eff_path):
		parsed = JSON.parse_string(FileAccess.get_file_as_string(eff_path))
	var built: Dictionary = {}
	if parsed is Dictionary and (parsed as Dictionary).get("stages", null) is Array:
		for item_v in (parsed as Dictionary)["stages"] as Array:
			if not (item_v is Dictionary):
				continue
			var item: Dictionary = item_v as Dictionary
			var k: String = str(item.get("kind", ""))
			var cid: int = int(item.get("place", -1))
			var stg: int = int(item.get("stage", 0))
			var fname: String = str(item.get("file", ""))
			if k == "" or k == "level" or cid < 0 or stg <= 0 or fname == "":
				continue
			var tv: Variant = item.get("tile", null)
			var tile_arr: Array = (
				[int((tv as Array)[0]), int((tv as Array)[1])] if (tv is Array and (tv as Array).size() >= 2) else []
			)
			built["%d:%s:%d" % [cid, k, stg]] = {
				"file": fname, "tile": tile_arr, "size_tiles": float(item.get("size_tiles", 0.0))
			}
	_geo_mutex.lock()
	if not _stage_manifest_loaded or has_explicit:
		_stage_manifest_idx = built
		_stage_manifest_loaded = true
	_geo_mutex.unlock()
