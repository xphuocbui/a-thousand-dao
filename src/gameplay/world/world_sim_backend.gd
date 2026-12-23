class_name WorldSimBackend
extends RefCounted
## ADR-0015 ClassDB-only GDScript adapter for the native C++17 [code]world_core[/code] GDExtension.

const _MAX_GEO_CACHE_ENTRIES: int = 16
const _EXTENSION_PATH: String = "res://bin/world_core.gdextension"

## Runtime toggle for tests and benchmarking to force pure GDScript fallback.
static var force_gdscript: bool = false

static var _mutex: Mutex = Mutex.new()
static var _core: RefCounted = null
static var _geo_cache: Dictionary = {}
static var _geo_inv_by_db: Dictionary = {}
static var _geo_inv_all: int = 0
static var _registered_travel_keys: Dictionary = {}
static var _load_attempted: bool = false
static var _warned_offthread_load: bool = false
static var _env_force_gd: int = -1 # -1 unchecked, 0 false, 1 true
static var _classes_core_geo: int = -1 # -1 unchecked, 0 unavailable, 1 available
static var _class_dao_do: int = -1 # -1 unchecked, 0 unavailable, 1 available


static func _ensure_extension_loaded() -> void:
	if (_classes_core_geo >= 0 and _class_dao_do >= 0) or _mutex == null:
		return
	_mutex.lock()
	var has_cg: bool = _classes_core_geo == 1 or (ClassDB.class_exists(&"WorldSimCore") and ClassDB.class_exists(&"NativeWorldGeo"))
	var has_dao: bool = _class_dao_do == 1 or ClassDB.class_exists(&"NativeDaoDoTree")
	if (has_cg and has_dao) or _load_attempted:
		_classes_core_geo = 1 if has_cg else 0
		_class_dao_do = 1 if has_dao else 0
		_load_attempted = true
		_mutex.unlock()
		return
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		if has_cg: _classes_core_geo = 1
		if has_dao: _class_dao_do = 1
		if not _warned_offthread_load:
			_warned_offthread_load = true
			push_warning("WorldSimBackend: native world_core extension is not loaded; skipping off-thread GDExtensionManager.load_extension().")
		_mutex.unlock()
		return
	if FileAccess.file_exists(_EXTENSION_PATH) and not GDExtensionManager.is_extension_loaded(_EXTENSION_PATH):
		GDExtensionManager.load_extension(_EXTENSION_PATH)
	_classes_core_geo = 1 if (has_cg or (ClassDB.class_exists(&"WorldSimCore") and ClassDB.class_exists(&"NativeWorldGeo"))) else 0
	_class_dao_do = 1 if (has_dao or ClassDB.class_exists(&"NativeDaoDoTree")) else 0
	_load_attempted = true
	_mutex.unlock()


static func _forced_gdscript() -> bool:
	if force_gdscript:
		return true
	if _env_force_gd < 0:
		_env_force_gd = 1 if OS.get_environment("WORLD_SIM_FORCE_GDSCRIPT") == "1" else 0
	return _env_force_gd != 0


## Resets cached environment override and ClassDB availability flags (for tests toggling env vars).
static func reset_backend_cache() -> void:
	if _mutex != null: _mutex.lock()
	_env_force_gd = -1
	_classes_core_geo = -1
	_class_dao_do = -1
	_load_attempted = false
	_warned_offthread_load = false
	if _mutex != null: _mutex.unlock()


## Returns true when native [code]world_core[/code] classes are registered and GDScript fallback is not forced.
static func is_native_available() -> bool:
	if _forced_gdscript():
		return false
	if _classes_core_geo >= 0:
		return _classes_core_geo == 1
	_ensure_extension_loaded()
	return _classes_core_geo == 1


## Lazily instantiates and returns the shared [code]WorldSimCore[/code] handle, or [code]null[/code].
static func get_core() -> RefCounted:
	if _forced_gdscript():
		return null
	if _classes_core_geo == 1:
		var cached: RefCounted = _core
		if cached != null:
			return cached
	if not is_native_available():
		return null
	_mutex.lock()
	if _core == null and _classes_core_geo == 1:
		var inst: Object = ClassDB.instantiate(&"WorldSimCore")
		if inst is RefCounted:
			_core = inst as RefCounted
	var out: RefCounted = _core
	_mutex.unlock()
	return out


## Instantiates a fresh [code]NativeWorldGeo[/code] handle, or returns [code]null[/code] if unavailable.
static func new_geo() -> RefCounted:
	if not is_native_available():
		return null
	var inst: Object = ClassDB.instantiate(&"NativeWorldGeo")
	return inst as RefCounted if inst is RefCounted else null


## Clears cached native handles and baked geography bundles (for test isolation / leak checks).
static func clear_caches() -> void:
	_mutex.lock()
	_env_force_gd = -1
	if _core != null:
		if _core.has_method(&"evict_agency_cache"):
			_core.call(&"evict_agency_cache", -1)
		if _core.has_method(&"evict_money_cache"):
			_core.call(&"evict_money_cache", -1)
		if _core.has_method(&"evict_s2_cache"):
			_core.call(&"evict_s2_cache", -1)
	_geo_cache.clear()
	_registered_travel_keys.clear()
	_core = null
	_mutex.unlock()
	_reset_travel_mats()


static func _reset_travel_mats() -> void:
	if NpcTravelCostMatrix._cache_mutex != null: NpcTravelCostMatrix._cache_mutex.lock()
	for cached_mat in NpcTravelCostMatrix._cache.values():
		if cached_mat is NpcTravelCostMatrix: (cached_mat as NpcTravelCostMatrix)._native_registered = false
	if NpcTravelCostMatrix._cache_mutex != null: NpcTravelCostMatrix._cache_mutex.unlock()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	var core_ref: RefCounted = null
	if _mutex != null:
		_mutex.lock()
		_geo_cache.erase(db_id)
		_geo_inv_by_db.erase(db_id)
		core_ref = _core
		_mutex.unlock()
	else:
		_geo_cache.erase(db_id)
		_geo_inv_by_db.erase(db_id)
		core_ref = _core
	if core_ref != null:
		for evict_m in [&"evict_agency_cache", &"evict_money_cache", &"evict_s2_cache", &"evict_tie_cause_cache", &"evict_tie_hook_cache"]:
			if core_ref.has_method(evict_m): core_ref.call(evict_m, db_id)


## Returns a monotonic geo-invalidation version for [param db_id] (bumped by [method invalidate_geo_bundle_cache]).
static func geo_invalidation_version(db_id: int) -> int:
	return _geo_inv_all + int(_geo_inv_by_db.get(db_id, 0))


## Invalidates cached baked [code]NativeWorldGeo[/code] bundles (and matching [MapProduction] cached
## place rows containing [code]land_d[/code]) for [param db], or all worlds when [param db] is [code]null[/code].
static func invalidate_geo_bundle_cache(db: WorldDB = null) -> void:
	if db == null:
		if _mutex != null:
			_mutex.lock()
			_geo_cache.clear()
			_geo_inv_by_db.clear()
			_geo_inv_all += 1
			_mutex.unlock()
		else:
			_geo_cache.clear()
			_geo_inv_by_db.clear()
			_geo_inv_all += 1
		MapProduction.invalidate_prod_places_cache(null)
		return
	var db_id: int = db.get_instance_id()
	if _mutex != null:
		_mutex.lock()
		_geo_cache.erase(db_id)
		_geo_inv_by_db[db_id] = int(_geo_inv_by_db.get(db_id, 0)) + 1
		_mutex.unlock()
	else:
		_geo_cache.erase(db_id)
		_geo_inv_by_db[db_id] = int(_geo_inv_by_db.get(db_id, 0)) + 1
	MapProduction.invalidate_prod_places_cache(db)


## Invalidates the cached [code]NativeWorldGeo[/code] bundle for [param db].
static func invalidate_geo_cache(db: WorldDB, bump_places: bool = true) -> void:
	if db == null:
		return
	if bump_places: db.bump_places_version()
	db.bump_geo_places_version()
	invalidate_geo_bundle_cache(db)


## Computes exact lexicographical integer ranks for [param keys] (identical to GDScript String `<`).
static func compute_lex_ranks(keys: PackedStringArray) -> PackedInt32Array:
	var n: int = keys.size()
	if n == 0:
		return PackedInt32Array()
	var core: RefCounted = get_core()
	if core != null and core.has_method(&"compute_string_lex_ranks"):
		var native_res: Variant = core.call(&"compute_string_lex_ranks", keys)
		if native_res is PackedInt32Array and (native_res as PackedInt32Array).size() == n:
			return native_res as PackedInt32Array
	var ranks := PackedInt32Array()
	ranks.resize(n)
	var seen: Dictionary = {}
	var uniq: Array[String] = []
	for k in keys:
		if not seen.has(k):
			seen[k] = true
			uniq.append(k)
	uniq.sort()
	var rank_map: Dictionary = {}
	for i in uniq.size():
		rank_map[uniq[i]] = i
	for i in n:
		ranks[i] = int(rank_map[keys[i]])
	return ranks


## Returns a cached baked [code]NativeWorldGeo[/code] bundle for ([param gd], [param db]), baking once on first use.
static func pack_world_geo_cached(gd: GameData, db: WorldDB) -> Dictionary:
	if gd == null or db == null or not is_native_available():
		return {}
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var n_provs: int = db.count(Provinces.TABLE)
	var geo_pl_ver: int = db.geo_places_version()
	var n_regs: int = db.count("regions")
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))
	_mutex.lock()
	var hit: Variant = _geo_cache.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if (
			is_instance_id_valid(db_id)
			and is_same(instance_from_id(db_id), db)
			and int(hd.get("gd_id", -1)) == gd_id
			and int(hd.get("n_provs", -1)) == n_provs
			and int(hd.get("geo_pl_ver", -1)) == geo_pl_ver
			and int(hd.get("n_regs", -1)) == n_regs
			and str(hd.get("seed_s", "")) == seed_s
		):
			_mutex.unlock()
			return hd
	_mutex.unlock()
	var built: Dictionary = bake_world_geo(gd, db)
	if built.is_empty():
		return {}
	_mutex.lock()
	if _geo_cache.size() >= _MAX_GEO_CACHE_ENTRIES:
		_prune_dead_ids(_geo_cache)
	_geo_cache[db_id] = built
	_mutex.unlock()
	return built


## Patches a cached [code]NativeWorldGeo[/code] entry in place (only when [code]geo_pl_ver[/code], counts, seed,
## and optional [param gd] match); returns false on miss/stale/error so callers fall back to full invalidation.
static func patch_geo_cached(db: WorldDB, method: StringName, a: Variant, b: Variant = null, gd: GameData = null) -> bool:
	if db == null or not is_native_available():
		return false
	var db_id: int = db.get_instance_id()
	var n_provs: int = db.count(Provinces.TABLE)
	var geo_ver: int = db.geo_places_version()
	var n_regs: int = db.count("regions")
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))
	_mutex.lock()
	var hit: Variant = _geo_cache.get(db_id)
	var hd: Dictionary = hit as Dictionary if hit is Dictionary else {}
	var geo: RefCounted = hd.get("geo") as RefCounted
	if (
		hd.is_empty() or geo == null or not geo.has_method(method)
		or not is_instance_id_valid(db_id) or not is_same(instance_from_id(db_id), db)
		or (gd != null and int(hd.get("gd_id", -1)) != gd.get_instance_id())
		or int(hd.get("n_provs", -1)) != n_provs or int(hd.get("geo_pl_ver", -1)) != geo_ver
		or int(hd.get("n_regs", -1)) != n_regs or str(hd.get("seed_s", "")) != seed_s
	):
		_mutex.unlock()
		return false
	var res_v: Variant = geo.call(method, a) if b == null else geo.call(method, a, b)
	var ok: bool = res_v is Dictionary and bool((res_v as Dictionary).get("ok", false))
	if ok:
		var res_d: Dictionary = res_v as Dictionary
		var added_v: Variant = res_d.get("added_territories")
		if added_v is PackedStringArray and not (added_v as PackedStringArray).is_empty():
			var tn: PackedStringArray = hd.get("terr_names", PackedStringArray())
			tn.append_array(added_v as PackedStringArray)
			var nt: int = int(res_d.get("n_terrs", tn.size()))
			hd["terr_names"] = tn if tn.size() == nt else (geo.call(&"get_territory_names") as PackedStringArray)
	_mutex.unlock()
	return ok


## In-place delta patch for site place territories on the cached [code]NativeWorldGeo[/code].
static func patch_geo_place_territories(db: WorldDB, place_ids: PackedStringArray, new_territory_ids: PackedStringArray) -> bool:
	return patch_geo_cached(db, &"patch_place_territories", place_ids, new_territory_ids)


## In-place delta patch for site grades/outputs on the cached [code]NativeWorldGeo[/code].
static func patch_geo_site_grades(db: WorldDB, params: Dictionary, gd: GameData = null) -> bool:
	return patch_geo_cached(db, &"patch_site_grades", params, null, gd)


static func _pack_herb_split(
	grounds: Array,
	rw_map: Dictionary,
	rw_idx: int,
	good_gi: Dictionary,
	offsets: PackedInt32Array,
	weights: PackedInt64Array,
	gis: PackedInt32Array,
	ranks: PackedInt32Array,
	totals: PackedInt64Array
) -> float:
	offsets.append(weights.size())
	var wsum: float = 0.0
	var tot_w: int = 0
	var wk := PackedStringArray()
	for g in grounds:
		var hid: String = str(g.herb)
		var rw_e: Variant = rw_map.get(hid)
		var rw: float = float((rw_e as Array)[rw_idx]) if rw_e != null else 1.0
		var fit_v: float = float(g.fit)
		wsum += fit_v * rw
		var wi: int = int(round(fit_v * rw * 1000000.0))
		wk.append(hid)
		weights.append(wi)
		gis.append(int(good_gi.get(hid, -1)))
		tot_w += wi
	for rk in compute_lex_ranks(wk):
		ranks.append(rk)
	totals.append(tot_w)
	return wsum


## Builds and bakes a fresh [code]NativeWorldGeo[/code] handle and metadata bundle from ([param gd], [param db]).
static func bake_world_geo(gd: GameData, db: WorldDB) -> Dictionary:
	if gd == null or db == null:
		return {}
	var geo: RefCounted = new_geo()
	if geo == null:
		return {}
	var p_bundle: Dictionary = Provinces._prov_meta_bundle(gd, db)
	var gm: Dictionary = Provinces._good_meta_map(gd)
	var mp_cfg: Dictionary = MapProduction._cfg(gd)
	var pv_cfg: Dictionary = Provinces.cfg(gd)
	var all_v: Array = p_bundle.all_v
	var all_vid: PackedStringArray = p_bundle.all_vid
	var all_is_set: PackedByteArray = p_bundle.all_is_set
	var set_v: Array = p_bundle.set_v
	var wild_v: Array = p_bundle.wild_v
	var vid_to_pidx: Dictionary = p_bundle.vid_to_pidx
	var reg_recs: Array = p_bundle.reg_recs
	var rid_to_ridx: Dictionary = p_bundle.rid_to_ridx
	var n_provs: int = all_v.size()
	var n_settled: int = set_v.size()
	var n_wild: int = wild_v.size()
	var n_regs: int = reg_recs.size()
	var gi_to_good: PackedStringArray = gm.gi_to_good
	var gi_to_ci: PackedInt32Array = gm.gi_to_ci
	var good_gi: Dictionary = gm.good_gi
	var cls_names: PackedStringArray = gm.cls_names
	var cls_kind: PackedInt32Array = gm.cls_kind
	var n_goods: int = gi_to_good.size()
	var n_cls: int = cls_names.size()
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))
	var wd_rows: Array = Provinces._wild_direct_rows(gd, db, p_bundle)
	var wd_wpidx := PackedInt32Array()
	var wd_offsets := PackedInt32Array()
	var wd_sidx := PackedInt32Array()
	var wd_share := PackedFloat64Array()
	wd_wpidx.resize(wd_rows.size())
	wd_offsets.resize(wd_rows.size() + 1)
	for wi in wd_rows.size():
		var row: Array = wd_rows[wi] as Array
		wd_wpidx[wi] = int(row[3])
		wd_offsets[wi] = wd_sidx.size()
		var t_sidx: PackedInt32Array = row[1] as PackedInt32Array
		var t_sh: PackedFloat64Array = row[2] as PackedFloat64Array
		for ti in t_sidx.size():
			wd_sidx.append(t_sidx[ti])
			wd_share.append(t_sh[ti])
	wd_offsets[wd_rows.size()] = wd_sidx.size()
	var ss_total := PackedInt64Array()
	var ss_offsets := PackedInt32Array()
	var ss_weights := PackedInt64Array()
	var ss_gi := PackedInt32Array()
	var ss_ranks := PackedInt32Array()
	var beast_sg_idx: int = -1
	var res_to_sg: Dictionary = {}
	var beast_entry: Array = MapProduction._beast_ws_entry(gd)
	var beast_ws: Array = beast_entry[0] as Array
	var beast_tot: int = int(beast_entry[1])
	if beast_tot > 0 and not beast_ws.is_empty():
		beast_sg_idx = ss_total.size()
		ss_offsets.append(ss_weights.size())
		ss_total.append(beast_tot)
		var bkeys := PackedStringArray()
		for e in beast_ws:
			var bk: String = str((e as Array)[0])
			bkeys.append(bk)
			ss_weights.append(int((e as Array)[1]))
			ss_gi.append(int(good_gi.get(bk, -1)))
		for rk in compute_lex_ranks(bkeys):
			ss_ranks.append(rk)
	var sp_raw: Dictionary = MapProduction._site_split_map(gd)
	for res_k in sp_raw:
		var spe: Array = sp_raw[res_k] as Array
		var stot: int = int(spe[1])
		if stot <= 0:
			continue
		var skeys: PackedStringArray = spe[2] as PackedStringArray
		var sweights: PackedInt64Array = spe[3] as PackedInt64Array
		res_to_sg[str(res_k)] = ss_total.size()
		ss_offsets.append(ss_weights.size())
		ss_total.append(stot)
		for k_i in skeys.size():
			ss_weights.append(sweights[k_i])
			ss_gi.append(int(good_gi.get(skeys[k_i], -1)))
		for rk in compute_lex_ranks(skeys):
			ss_ranks.append(rk)
	ss_offsets.append(ss_weights.size())
	var rw_map: Dictionary = MapProduction._herb_rw_map(gd)
	var rare_kinds: Array = Array(mp_cfg.get("rare_ground", {}).get("kinds", []))
	var unit_vals: Dictionary = mp_cfg.unit_value
	var rec_rates: Dictionary = mp_cfg.recover_rate
	var so_cfg: Dictionary = mp_cfg.get("settlement_output", {})
	var loc_places: Array = []
	var loc_pidx := PackedInt32Array()
	var loc_ridx := PackedInt32Array()
	var loc_land_d := PackedFloat64Array()
	var loc_s_top := PackedFloat64Array()
	var loc_wsum := PackedFloat64Array()
	var loc_ore_gi := PackedInt32Array()
	var loc_split_total := PackedInt64Array()
	var loc_split_offsets := PackedInt32Array()
	var loc_split_weights := PackedInt64Array()
	var loc_split_gi := PackedInt32Array()
	var loc_split_ranks := PackedInt32Array()
	var hs_places: Array = []
	var hs_pidx := PackedInt32Array()
	var hs_ridx := PackedInt32Array()
	var hs_base_output := PackedFloat64Array()
	var hs_reserve_max := PackedFloat64Array()
	var hs_settle_w := PackedFloat64Array()
	var hs_split_total := PackedInt64Array()
	var hs_split_offsets := PackedInt32Array()
	var hs_split_weights := PackedInt64Array()
	var hs_split_gi := PackedInt32Array()
	var hs_split_ranks := PackedInt32Array()
	var site_places: Array = []
	var site_pidx := PackedInt32Array()
	var site_ridx := PackedInt32Array()
	var site_tidx := PackedInt32Array()
	var site_base_output := PackedFloat64Array()
	var site_reserve_max := PackedFloat64Array()
	var site_settle_w := PackedFloat64Array()
	var site_unit_val := PackedFloat64Array()
	var site_rec_rate := PackedFloat64Array()
	var site_sk_code := PackedInt32Array()
	var site_sres_gi := PackedInt32Array()
	var site_sres_idx := PackedInt32Array()
	var site_split_group := PackedInt32Array()
	var res_names := PackedStringArray()
	var res_to_idx: Dictionary = {}
	var terr_names := PackedStringArray()
	var terr_to_idx: Dictionary = {}
	var loc_place_ids := PackedStringArray(); var hs_place_ids := PackedStringArray(); var site_place_ids := PackedStringArray()
	for p in db.all("places"):
		var hl: bool = p.has("local")
		var hh: bool = p.has("herb_site")
		var hs: bool = p.has("site")
		if not (hl or hh or hs):
			continue
		var pid_s: String = str(p.get("id", ""))
		var pv_r: Dictionary = Provinces.of_place(gd, db, p) if n_provs > 0 else {}
		var pidx_p: int = int(vid_to_pidx.get(str(pv_r.id), -1)) if not pv_r.is_empty() else -1
		var ridx_p: int = int(rid_to_ridx.get(str(p.get("region_id", "")), -1))
		var land_d: float = LandQi.effective_base_density(p, true)
		if hl:
			var loc_i: Dictionary = p.local
			loc_places.append(p)
			loc_place_ids.append(pid_s)
			loc_pidx.append(pidx_p)
			loc_ridx.append(ridx_p)
			loc_land_d.append(land_d)
			loc_s_top.append(float(loc_i.get("s_top", 0.0)))
			loc_ore_gi.append(int(good_gi.get(str(loc_i.ore), -1)))
			loc_wsum.append(
				_pack_herb_split(
					loc_i.get("herbs", []),
					rw_map,
					0,
					good_gi,
					loc_split_offsets,
					loc_split_weights,
					loc_split_gi,
					loc_split_ranks,
					loc_split_total
				)
			)
		if hh:
			var hsite: Dictionary = p.herb_site
			var hw: float = float(hsite.get("settle_w", -1.0))
			if hw < 0.0:
				hw = MapProduction.settle_weight(gd, db, p)
			hs_places.append(p)
			hs_place_ids.append(pid_s)
			hs_pidx.append(pidx_p)
			hs_ridx.append(ridx_p)
			hs_base_output.append(float(hsite.base_output))
			hs_reserve_max.append(float(hsite.reserve_max))
			hs_settle_w.append(hw)
			_pack_herb_split(
				p.get("herb_grounds", []),
				rw_map,
				1 if (str(p.get("kind", "")) in rare_kinds) else 0,
				good_gi,
				hs_split_offsets,
				hs_split_weights,
				hs_split_gi,
				hs_split_ranks,
				hs_split_total
			)
		if hs:
			var s_rec: Dictionary = p.site
			var sw: float = float(s_rec.get("settle_w", -1.0))
			if sw < 0.0:
				sw = MapProduction.settle_weight(gd, db, p)
			var sk_i: String = str(s_rec.kind)
			var sr_i: String = str(s_rec.resource)
			var sk_code: int = (
				0
				if sk_i == "linh_thach"
				else (
					1
					if sk_i == "ore"
					else (2 if sk_i == "beast" else (3 if sk_i == "special" else (4 if sk_i == "herb" else 5)))
				)
			)
			var sres_i: int = int(res_to_idx.get(sr_i, -1))
			if sres_i < 0:
				sres_i = res_names.size()
				res_to_idx[sr_i] = sres_i
				res_names.append(sr_i)
			var t_str: String = str(p.get("territory", ""))
			var tidx_p: int = -1
			if t_str != "":
				tidx_p = int(terr_to_idx.get(t_str, -1))
				if tidx_p < 0:
					tidx_p = terr_names.size()
					terr_to_idx[t_str] = tidx_p
					terr_names.append(t_str)
			var sg_i: int = (
				beast_sg_idx
				if (sk_code == 2 and beast_sg_idx >= 0)
				else (int(res_to_sg[sr_i]) if (sk_code != 0 and res_to_sg.has(sr_i)) else -1)
			)
			site_places.append(p)
			site_place_ids.append(pid_s)
			site_pidx.append(pidx_p)
			site_ridx.append(ridx_p)
			site_tidx.append(tidx_p)
			site_base_output.append(float(s_rec.base_output))
			site_reserve_max.append(float(s_rec.reserve_max))
			site_settle_w.append(sw)
			site_unit_val.append(float(unit_vals.get(sr_i, 1)))
			site_rec_rate.append(float(rec_rates.get(sk_i, 0.01)))
			site_sk_code.append(sk_code)
			site_sres_gi.append(int(good_gi.get(sr_i, -1)))
			site_sres_idx.append(sres_i)
			site_split_group.append(sg_i)
	loc_split_offsets.append(loc_split_weights.size())
	hs_split_offsets.append(hs_split_weights.size())
	var a_cfg: Dictionary = pv_cfg.get("access", {})
	var desc := {
		"n_provs": n_provs, "n_settled": n_settled, "n_wild": n_wild, "n_regs": n_regs,
		"n_terrs": terr_names.size(), "n_goods": n_goods, "n_cls": n_cls, "n_res": res_names.size(),
		"gi_to_ci": gi_to_ci, "cls_kind": cls_kind, "prov_is_settled": all_is_set, "seed_s": seed_s, "prov_ids": all_vid,
		"set_pidx": p_bundle.set_pidx, "set_ridx": p_bundle.set_ridx, "set_base_slots": p_bundle.set_base, "set_land_infra": p_bundle.set_land,
		"wild_pidx": p_bundle.wild_pidx, "wild_ridx": p_bundle.wild_ridx, "wild_base_slots": p_bundle.wild_base,
		"wd_wpidx": wd_wpidx, "wd_offsets": wd_offsets, "wd_sidx": wd_sidx, "wd_share": wd_share,
		"inv_slot_pop_step": 1.0 / maxf(float(pv_cfg.get("slot_pop_step", 8.0)), 1e-9),
		"start_access_min": float(a_cfg.get("start_access_min", 0.5)),
		"strained_access": float(pv_cfg.get("events", {}).get("strained_access", 0.7)),
		"h_s_val": float(so_cfg.get("h_s", 0.0)), "o_s_val": float(so_cfg.get("o_s", 0.0)),
		"d_el": float(mp_cfg.demand_elasticity), "d_min": float(mp_cfg.demand_min), "d_max": float(mp_cfg.demand_max),
		"r_floor": float(mp_cfg.reserve_floor), "sustain_f": float(mp_cfg.sustain_frac),
		"scar_max": float(mp_cfg.scar_max), "spoils_mult": float(mp_cfg.get("spoils_mult", 0.5)),
		"ow_worked": float(mp_cfg.owner_w.worked), "ow_rested": float(mp_cfg.owner_w.rested), "ow_wild": float(mp_cfg.owner_w.wild),
		"herb_rec_rate": float(mp_cfg.recover_rate.herb),
		"loc_pidx": loc_pidx, "loc_ridx": loc_ridx, "loc_land_d": loc_land_d, "loc_s_top": loc_s_top, "loc_wsum": loc_wsum, "loc_ore_gi": loc_ore_gi,
		"loc_split_total": loc_split_total, "loc_split_offsets": loc_split_offsets, "loc_split_weights": loc_split_weights, "loc_split_gi": loc_split_gi, "loc_split_ranks": loc_split_ranks,
		"hs_pidx": hs_pidx, "hs_ridx": hs_ridx, "hs_base_output": hs_base_output, "hs_reserve_max": hs_reserve_max, "hs_settle_w": hs_settle_w,
		"hs_split_total": hs_split_total, "hs_split_offsets": hs_split_offsets, "hs_split_weights": hs_split_weights, "hs_split_gi": hs_split_gi, "hs_split_ranks": hs_split_ranks,
		"ss_total": ss_total, "ss_offsets": ss_offsets, "ss_weights": ss_weights, "ss_gi": ss_gi, "ss_ranks": ss_ranks,
		"site_pidx": site_pidx, "site_ridx": site_ridx, "site_tidx": site_tidx, "site_base_output": site_base_output,
		"site_reserve_max": site_reserve_max, "site_settle_w": site_settle_w, "site_unit_val": site_unit_val, "site_rec_rate": site_rec_rate,
		"site_sk_code": site_sk_code, "site_sres_gi": site_sres_gi, "site_sres_idx": site_sres_idx, "site_split_group": site_split_group,
		"site_place_ids": site_place_ids, "hs_place_ids": hs_place_ids, "loc_place_ids": loc_place_ids, "terr_names": terr_names,
	}
	if not bool(geo.call(&"bake", desc)):
		push_error("WorldSimBackend: NativeWorldGeo.bake failed: %s" % str(geo.call(&"get_error")))
		return {}
	return {
		"geo": geo,
		"gd_id": gd.get_instance_id(),
		"n_provs": n_provs,
		"geo_pl_ver": db.geo_places_version(),
		"n_regs": n_regs,
		"n_settled": n_settled,
		"n_wild": n_wild,
		"n_goods": n_goods,
		"n_cls": n_cls,
		"seed_s": seed_s,
		"all_v": all_v,
		"all_vid": all_vid,
		"set_v": set_v,
		"wild_v": wild_v,
		"reg_recs": reg_recs,
		"rid_to_ridx": rid_to_ridx,
		"vid_to_pidx": vid_to_pidx,
		"gi_to_good": gi_to_good,
		"good_gi": good_gi,
		"cls_names": cls_names,
		"res_names": res_names,
		"terr_names": terr_names,
		"loc_places": loc_places,
		"hs_places": hs_places,
		"site_places": site_places,
	}


static func _call_core_dict(method: StringName, params: Dictionary, check_method: bool = false) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or (check_method and not core.has_method(method)):
		return {}
	var res: Variant = core.call(method, params)
	return res as Dictionary if res is Dictionary else {}


static func _call_geo_dict(geo: RefCounted, method: StringName, params: Dictionary) -> Dictionary:
	if geo == null or not is_native_available():
		return {}
	var res: Variant = geo.call(method, params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]NativeWorldGeo.roll_province_events[/code].
static func roll_province_events(
	geo: RefCounted,
	abs_s: int,
	active_mod_flags: PackedByteArray,
	ev_names_utf8: PackedByteArray,
	ev_offsets: PackedInt32Array,
	ev_chances: PackedFloat64Array,
	ev_wild_mask: PackedByteArray
) -> PackedInt32Array:
	if geo == null or not is_native_available():
		return PackedInt32Array()
	var res: Variant = geo.call(
		&"roll_province_events", abs_s, active_mod_flags, ev_names_utf8, ev_offsets, ev_chances, ev_wild_mask
	)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]NativeWorldGeo.step_map_production[/code].
static func step_map_production(geo: RefCounted, params: Dictionary) -> Dictionary:
	return _call_geo_dict(geo, &"step_map_production", params)


## Dispatches [code]NativeWorldGeo.step_provinces[/code].
static func step_provinces(geo: RefCounted, params: Dictionary) -> Dictionary:
	return _call_geo_dict(geo, &"step_provinces", params)


## Dispatches [code]WorldSimCore.step_money_npcs[/code].
static func step_money_npcs(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_money_npcs", params)


## Returns true when the loaded [code]WorldSimCore[/code] exposes cached per-WorldDB money kernels.
static func has_money_cached_kernels() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"step_money_npcs_cached")


## Dispatches [code]WorldSimCore.step_money_npcs_cached[/code].
static func step_money_npcs_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_money_npcs_cached", params, true)


## Dispatches [code]WorldSimCore.flush_money_purses_cached[/code].
static func flush_money_purses_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"flush_money_purses_cached", params, true)


## Returns the cached post-basket purses array for [param db_id] (used on rare mission scarcity fallback).
static func get_money_cached_purses(db_id: int) -> PackedFloat64Array:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"get_money_cached_purses"):
		return PackedFloat64Array()
	var res: Variant = core.call(&"get_money_cached_purses", db_id)
	return res as PackedFloat64Array if res is PackedFloat64Array else PackedFloat64Array()


## Dispatches [code]WorldSimCore.apply_mission_payouts_and_sum[/code].
static func apply_mission_payouts_and_sum(
	purses: PackedFloat64Array,
	old_purses: PackedFloat64Array,
	soa_s5: PackedInt32Array,
	miss_pay_s5: PackedFloat64Array,
	alive_mask: PackedByteArray
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"apply_mission_payouts_and_sum", purses, old_purses, soa_s5, miss_pay_s5, alive_mask)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.sum_living_purses[/code].
static func sum_living_purses(purses: PackedFloat64Array, alive_mask: PackedByteArray = PackedByteArray(), init_sum: float = 0.0) -> float:
	var core: RefCounted = get_core()
	return NAN if core == null else float(core.call(&"sum_living_purses", purses, alive_mask, init_sum))

## Dispatches [code]WorldSimCore.sum_living_purses_packed[/code].
static func sum_living_purses_packed(purses: PackedFloat64Array, alive_mask: PackedByteArray = PackedByteArray(), init_sum: float = 0.0) -> float:
	var core: RefCounted = get_core()
	return NAN if (core == null or not core.has_method(&"sum_living_purses_packed")) else float(core.call(&"sum_living_purses_packed", purses, alive_mask, init_sum))


## Dispatches [code]WorldSimCore.step_economy_markets[/code].
static func step_economy_markets(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_economy_markets", params)


## Dispatches [code]WorldSimCore.step_trade_compose[/code].
static func step_trade_compose(
	pool_in: PackedFloat64Array,
	own_in: PackedFloat64Array,
	imp_in: PackedFloat64Array,
	sold_in: PackedFloat64Array,
	bought_in: PackedFloat64Array,
	uval_in: PackedFloat64Array,
	draw: float,
	exports: float,
	dust: float,
	need_ex: bool = true
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(
		&"step_trade_compose", pool_in, own_in, imp_in, sold_in, bought_in, uval_in, draw, exports, dust, need_ex
	)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_sect_attitudes[/code].
static func step_sect_attitudes(params: Dictionary, extra: Dictionary = {}) -> Dictionary:
	if extra.is_empty(): return _call_core_dict(&"step_sect_attitudes", params)
	var core: RefCounted = get_core()
	if core == null: return {}
	var res: Variant = core.call(&"step_sect_attitudes", params, extra)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_cave_abode[/code].
static func step_cave_abode(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_cave_abode", params)


## Dispatches [code]WorldSimCore.step_cave_abode_cached[/code].
static func step_cave_abode_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_cave_abode_cached", params, true)


## Dispatches [code]WorldSimCore.step_s2_people_batch[/code] (Tier 2C Kernel 5).
static func step_s2_people_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_s2_people_batch", params, true)


## Returns true when the loaded [code]WorldSimCore[/code] exposes cached per-WorldDB S2 kernel.
static func has_s2_cached_kernel() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"step_s2_people_cached")


## Dispatches [code]WorldSimCore.step_s2_people_cached[/code].
static func step_s2_people_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"step_s2_people_cached", params, true)


## Dispatches [code]WorldSimCore.recompute_talent_place[/code] (Tier 2C Kernel 6).
static func recompute_talent_place(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"recompute_talent_place", params, true)


## Dispatches [code]WorldSimCore.build_travel_cost_matrix[/code] (Phase 3 Story 3.3b).
static func build_travel_cost_matrix(params: Dictionary) -> Dictionary:
	var res: Dictionary = _call_core_dict(&"build_travel_cost_matrix", params, true)
	if not res.is_empty():
		var ck: String = str(params.get("cache_key", ""))
		if ck != "":
			_mutex.lock()
			_registered_travel_keys[ck] = true
			_mutex.unlock()
	return res


## Dispatches [code]WorldSimCore.register_travel_matrix[/code] (Phase 3 Story 3.3b).
static func register_travel_matrix(params: Dictionary) -> bool:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"register_travel_matrix"):
		return false
	var ok: bool = bool(core.call(&"register_travel_matrix", params))
	if ok:
		var ck: String = str(params.get("cache_key", ""))
		if ck != "":
			_mutex.lock()
			_registered_travel_keys[ck] = true
			_mutex.unlock()
	return ok


## Ensures [param matrix] ([NpcTravelCostMatrix]) is registered on the active native [code]WorldSimCore[/code]
## instance, transparently re-registering after [method clear_caches] replaced [member _core].
static func ensure_travel_matrix_registered(matrix: RefCounted) -> bool:
	if matrix == null or not is_native_available():
		return false
	var ck: String = str(matrix.call(&"cache_key"))
	if ck == "":
		return false
	_mutex.lock()
	var known: bool = _registered_travel_keys.has(ck)
	_mutex.unlock()
	if known:
		return true
	matrix.set(&"_native_registered", false)
	return bool(matrix.call(&"ensure_native_registered"))


## Dispatches [code]WorldSimCore.agency_step_travelers_batch[/code] (Phase 3 Story 3.3b).
static func agency_step_travelers_batch(
	cache_key: String,
	o_idx: PackedInt32Array,
	d_idx: PackedInt32Array,
	realm: PackedInt32Array,
	elapsed: PackedInt32Array,
	total: PackedInt32Array
) -> PackedInt32Array:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"agency_step_travelers_batch"):
		return PackedInt32Array()
	var res: Variant = core.call(&"agency_step_travelers_batch", cache_key, o_idx, d_idx, realm, elapsed, total)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]WorldSimCore.agency_step_active_travelers[/code] (Phase 3 Story 3.3b).
static func agency_step_active_travelers(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_step_active_travelers", params, true)


## Dispatches [code]WorldSimCore.compute_lex_ranks_from_bytes[/code] (Phase 3 Story 3.3b).
static func compute_lex_ranks_from_bytes(bytes: PackedByteArray, offsets: PackedInt32Array) -> PackedInt32Array:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"compute_lex_ranks_from_bytes"):
		return PackedInt32Array()
	var res: Variant = core.call(&"compute_lex_ranks_from_bytes", bytes, offsets)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]WorldSimCore.agency_eval_due_batch[/code] (Phase 3 Story 3.3b).
static func agency_eval_due_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_eval_due_batch", params, true)


## Dispatches [code]WorldSimCore.agency_filter_due_batch[/code] (Phase 3 Story 3.3b).
static func agency_filter_due_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_filter_due_batch", params, true)


## Dispatches [code]WorldSimCore.agency_score_and_plan_batch[/code] (Phase 3 Story 3.3b).
static func agency_score_and_plan_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_score_and_plan_batch", params, true)


## Dispatches [code]WorldSimCore.agency_build_coloc_shortlists[/code] (Phase 3 Story 3.3b).
static func agency_build_coloc_shortlists(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_build_coloc_shortlists", params, true)


## Dispatches [code]WorldSimCore.build_pid_tables[/code] (Phase 3 Story 3.3b).
static func build_pid_tables(keys: PackedStringArray, phase_prefix_hash: int) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"build_pid_tables"):
		return {}
	var res: Variant = core.call(&"build_pid_tables", keys, phase_prefix_hash)
	return res as Dictionary if res is Dictionary else {}


## Returns true when the loaded [code]WorldSimCore[/code] exposes cached C++ agency state kernels.
static func has_agency_cached_kernels() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"agency_sync_state")


## Evicts cached native [code]AgencyWorldState[/code] for [param db_id] (`< 0` clears all).
static func evict_agency_cache(db_id: int) -> void:
	var core: RefCounted = get_core()
	if core != null and core.has_method(&"evict_agency_cache"):
		core.call(&"evict_agency_cache", db_id)
	if db_id == 0 or db_id == -1:
		_mutex.lock(); _registered_travel_keys.clear(); _mutex.unlock()
		_reset_travel_mats()


## Dispatches [code]WorldSimCore.agency_sync_state[/code] (Phase 3 Story 3.3b Part 3).
static func agency_sync_state(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_sync_state", params, true)


## Dispatches [code]WorldSimCore.agency_step_travelers_cached[/code] (Phase 3 Story 3.3b Part 3).
static func agency_step_travelers_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_step_travelers_cached", params, true)


## Dispatches [code]WorldSimCore.agency_eval_and_commit_cached[/code] (Phase 3 Story 3.3b Part 3).
static func agency_eval_and_commit_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_eval_and_commit_cached", params, true)


## Dispatches [code]WorldSimCore.agency_coloc_cached[/code] (Phase 3 Story 3.3b Part 3).
static func agency_coloc_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_coloc_cached", params, true)


## Dispatches [code]WorldSimCore.agency_resolve_coloc_chunk[/code] (Phase 3 Story 3.3b Part 4).
static func agency_resolve_coloc_chunk(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"agency_resolve_coloc_chunk", params, true)


## True when [code]WorldSimCore.agency_resolve_coloc_chunk[/code] is available in the loaded DLL.
static func has_agency_coloc_chunk_kernel() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"agency_resolve_coloc_chunk")


## Dispatches [code]WorldSimCore.agency_find_vowed_dao_bond_slots[/code] (Cycle 7c S8.3 fast path).
## Returns `null` when native is disabled or unavailable so GDScript falls back cleanly.
static func agency_find_vowed_dao_bond_slots(db_id: int, slot_recs: Array) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"agency_find_vowed_dao_bond_slots")) else core.call(&"agency_find_vowed_dao_bond_slots", db_id, slot_recs)


## Dispatches [code]WorldSimCore.build_static_place_cache[/code] (Phase 3 Story 3.3b Part 3).
static func build_static_place_cache(
	places_tbl: Dictionary, markets_tbl: Dictionary, canon_sr_names: PackedStringArray
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"build_static_place_cache"):
		return {}
	var res: Variant = core.call(&"build_static_place_cache", places_tbl, markets_tbl, canon_sr_names)
	return res as Dictionary if res is Dictionary else {}


## Returns true when [code]WorldSimCore.ties_hook_pass_cached[/code] is available in the loaded DLL.
static func has_ties_hook_pass_kernel() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"ties_hook_pass_cached")


## Dispatches [code]WorldSimCore.ties_hook_pass_cached[/code] (Wave 4 native S8b hook pass).
static func ties_hook_pass_cached(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"ties_hook_pass_cached", params, true)


## Returns true when [code]WorldSimCore.event_pulse_prefilter[/code] is available in the loaded DLL.
static func has_event_prefilter_kernels() -> bool:
	var core: RefCounted = get_core()
	return core != null and core.has_method(&"event_pulse_prefilter") and core.has_method(&"event_filter_cand_meta")


## Dispatches [code]WorldSimCore.event_pulse_prefilter[/code] (Wave 4 native S8 pulse filter).
static func event_pulse_prefilter(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"event_pulse_prefilter", params, true)


## Dispatches [code]WorldSimCore.event_filter_cand_meta[/code] (Wave 4 native S8 pacing/static filter).
static func event_filter_cand_meta(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"event_filter_cand_meta", params, true)


## Dispatches [code]WorldSimCore.contains_object_variant[/code] (Wave 3 native save security check).
## Returns [code]bool[/code] when native is active, or [code]null[/code] for GDScript fallback.
static func contains_object_variant(v: Variant) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"contains_object_variant"):
		return null
	return bool(core.call(&"contains_object_variant", v))


## Dispatches [code]WorldSimCore.validate_db_dict[/code] (Wave 3 native save DB validation).
## Returns error [code]String[/code] (empty on success) when native is active, or [code]null[/code] for fallback.
static func validate_db_dict(raw_db: Dictionary, table_names: PackedStringArray) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"validate_db_dict"):
		return null
	var res: Variant = core.call(&"validate_db_dict", raw_db, table_names)
	return res as String if res is String else null


## Dispatches [code]WorldSimCore.pack_tech_pool[/code] (Wave 3 native tech-pool serialization).
## Returns `{tables, pool}` when native is active, or `{}` for GDScript fallback.
static func pack_tech_pool(tables: Dictionary, copy_tables: bool) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"pack_tech_pool"):
		return {}
	var res: Variant = core.call(&"pack_tech_pool", tables, copy_tables)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.expand_tech_pool[/code] (Wave 3 native tech-pool hydration).
## Returns error [code]String[/code] (empty on success) when native is active, or [code]null[/code] for fallback.
static func expand_tech_pool(tables: Dictionary, tech_pool: Array) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"expand_tech_pool"):
		return null
	var res: Variant = core.call(&"expand_tech_pool", tables, tech_pool)
	return res as String if res is String else null


## Returns true when [code]NativeDaoDoTree[/code] is registered in [ClassDB] and GDScript fallback is not forced.
static func is_native_dao_do_tree_available() -> bool:
	if _forced_gdscript():
		return false
	if _class_dao_do >= 0:
		return _class_dao_do == 1
	_ensure_extension_loaded()
	return _class_dao_do == 1


## Instantiates a fresh [code]NativeDaoDoTree[/code] handle via ClassDB, or returns [code]null[/code].
static func new_dao_do_tree() -> RefCounted:
	if not is_native_dao_do_tree_available():
		return null
	var inst: Object = ClassDB.instantiate(&"NativeDaoDoTree")
	return inst as RefCounted if inst is RefCounted else null


## Bakes static CSR arrays into a [code]NativeDaoDoTree[/code] handle.
static func dao_do_bake(native_tree: RefCounted, desc: Dictionary) -> bool:
	return native_tree != null and is_native_dao_do_tree_available() and bool(native_tree.call(&"bake", desc))


## Dispatches [code]NativeDaoDoTree.path_to[/code] (Tier 2C Kernel 7A).
static func dao_do_path_to(
	native_tree: RefCounted,
	open_nodes: PackedInt32Array,
	target_id: int,
	block_mask: int,
	area_scales: PackedFloat64Array,
	road_purity: float,
	purity_price: float
) -> PackedInt32Array:
	if native_tree == null or not is_native_dao_do_tree_available():
		return PackedInt32Array()
	var res: Variant = native_tree.call(
		&"path_to", open_nodes, target_id, block_mask, area_scales, road_purity, purity_price
	)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]NativeDaoDoTree.sum_plain_mods[/code] (Tier 2C Kernel 7A).
static func dao_do_sum_plain_mods(
	native_tree: RefCounted,
	open_nodes: PackedInt32Array,
	area_scales: PackedFloat64Array,
	units_by_stat_idx: PackedFloat64Array
) -> Dictionary:
	if native_tree == null or not is_native_dao_do_tree_available():
		return {}
	var res: Variant = native_tree.call(&"sum_plain_mods", open_nodes, area_scales, units_by_stat_idx)
	return res as Dictionary if res is Dictionary else {}


static func _prune_dead_ids(cache: Dictionary) -> void:
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= _MAX_GEO_CACHE_ENTRIES:
		cache.clear()


## Fast C++17 scan of `items` for talismans and reserved owners (returns `{talisman_items, owners_with_reserved}` or `{}` if unavailable).
static func scan_items_for_talisman_migration(items_tbl: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_items_for_talisman_migration"):
		return {}
	var res: Variant = core.call(&"scan_items_for_talisman_migration", items_tbl)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 in-place hydration of `events` during `WorldDB.from_dict()` (returns `true` if handled natively).
static func hydrate_events_table(events_tbl: Dictionary, ev_tk: Array) -> bool:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"hydrate_events_table"):
		return false
	core.call(&"hydrate_events_table", events_tbl, ev_tk)
	return true


## Fast C++17 in-place hydration of `items` during `WorldDB.from_dict()` (returns `true` if handled natively).
static func hydrate_items_table(
	items_tbl: Dictionary,
	tech_defs: Dictionary,
	cp_defs: Array,
	art_defs: Array,
	share_defs: bool
) -> bool:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"hydrate_items_table"):
		return false
	core.call(&"hydrate_items_table", items_tbl, tech_defs, cp_defs, art_defs, share_defs)
	return true


## Fast C++17 in-place hydration of `people` during `WorldDB.from_dict()` (returns `true` if handled natively).
static func hydrate_people_table(people_tbl: Dictionary, tech_defs: Dictionary, share_defs: bool) -> bool:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"hydrate_people_table"):
		return false
	core.call(&"hydrate_people_table", people_tbl, tech_defs, share_defs)
	return true


## Fast C++17 single-pass scan of `people` for load-time legacy/natal/talisman migration.
static func scan_people_for_load_migration(
	people_tbl: Dictionary,
	tree_nodes_map: Dictionary,
	tree_baseline: String,
	player_id: String,
	owners_with_reserved: Dictionary
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_people_for_load_migration"):
		return {}
	var res: Variant = core.call(
		&"scan_people_for_load_migration", people_tbl, tree_nodes_map, tree_baseline, player_id, owners_with_reserved
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 scan of `events` for S11 `prune_old_events` candidates.
static func scan_prune_old_events_candidates(
	events_tbl: Dictionary,
	year: int,
	player_id: String,
	keep_years: int,
	agency_keep_years: int
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_prune_old_events_candidates"):
		return {}
	var res: Variant = core.call(
		&"scan_prune_old_events_candidates", events_tbl, year, player_id, keep_years, agency_keep_years
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 scan of `living_raw` for wanderer protégé candidates at `need_locs`.
static func collect_protege_by_loc(living_raw: Array, need_locs: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"collect_protege_by_loc")) else core.call(&"collect_protege_by_loc", living_raw, need_locs)


## Fast C++17 milestone lookup cache builder (`protege_by_sect`, `protege_by_loc`, `elder_rivals_by_sect`).
static func collect_milestone_lookup_cache(
	sects_tbl: Dictionary,
	people_tbl: Dictionary,
	living_raw: Array,
	need_protege_sects: Dictionary,
	need_protege_locs: Dictionary,
	need_elder_sects: Dictionary
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"collect_milestone_lookup_cache"):
		return {}
	var res: Variant = core.call(
		&"collect_milestone_lookup_cache",
		sects_tbl,
		people_tbl,
		living_raw,
		need_protege_sects,
		need_protege_locs,
		need_elder_sects
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 v2 co-location prose attachment + Tier-0/1 memory/trait op collector.
static func apply_coloc_v2_postpass(events_tbl: Dictionary, people_tbl: Dictionary, event_ids: Array) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"apply_coloc_v2_postpass")) else core.call(&"apply_coloc_v2_postpass", events_tbl, people_tbl, event_ids)


## Fast C++17 collector of tie-referenced cause event IDs for S11 event pruning.
static func collect_tie_cause_events(ties_tbl: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"collect_tie_cause_events")) else core.call(&"collect_tie_cause_events", ties_tbl)


## Fast C++17 bulk event removal + `_event_index` bucket compaction for `WorldDB.prune_events()`.
static func prune_events_bulk(events_tbl: Dictionary, event_index: Dictionary, event_index_ok: bool, event_ids: Array) -> int:
	var core: RefCounted = get_core()
	return -1 if (core == null or not core.has_method(&"prune_events_bulk")) else int(core.call(&"prune_events_bulk", events_tbl, event_index, event_index_ok, event_ids))


## Fast C++17 v2 co-location postpass: attaches prose, records Tier-0/1 memories, and pre-rolls trait evolution.
static func apply_coloc_v2_postpass_full(
	events_tbl: Dictionary,
	people_tbl: Dictionary,
	event_ids: Array,
	year: int,
	season: int,
	abs_season: int,
	ties_tbl: Dictionary = {},
	tie_pair: Dictionary = {}
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"apply_coloc_v2_postpass_full"):
		return {}
	var res: Variant = core.call(
		&"apply_coloc_v2_postpass_full", events_tbl, people_tbl, event_ids, year, season, abs_season, ties_tbl, tie_pair
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 ELO prefill for native co-location chunk resolution (`ratings=on`).
static func prefill_coloc_slot_elo(
	slot_recs: Array,
	ratings_tbl: Dictionary,
	trig_asl: PackedInt32Array,
	trig_bsl: PackedInt32Array,
	prov_cache: Dictionary,
	max_rl: int,
	slot_elo_in: PackedFloat64Array,
	slot_has_elo_in: PackedByteArray
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"prefill_coloc_slot_elo"):
		return {}
	var res: Variant = core.call(
		&"prefill_coloc_slot_elo",
		slot_recs,
		ratings_tbl,
		trig_asl,
		trig_bsl,
		prov_cache,
		max_rl,
		slot_elo_in,
		slot_has_elo_in
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 `TieTick.hook_pass()` execution (Rule 15a master + dao_lu `tie_rows`).
static func run_tie_hook_pass(
	hook_map: Dictionary,
	hook_by_pid: Dictionary,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	holders: Dictionary,
	marked: Array,
	season: int,
	slice_k: int,
	full_pass: bool,
	d_pct: float,
	m_pct: float
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"run_tie_hook_pass"):
		return {}
	var res: Variant = core.call(
		&"run_tie_hook_pass",
		hook_map,
		hook_by_pid,
		people_tbl,
		places_tbl,
		holders,
		marked,
		season,
		slice_k,
		full_pass,
		d_pct,
		m_pct
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 PeopleSoA dirty-slot batch sync (`WorldDB._flush_s2_dirty_queue()`).
static func flush_s2_dirty_slots(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"flush_s2_dirty_slots", params, true)


## Fast C++17 `NpcMilestones` ready-bucket scan and trigger roll.
static func milestone_eval_ready_bucket(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"milestone_eval_ready_bucket", params, true)


## Fast C++17 `NpcMilestones` batch intent / pure-resolve commit + memory logging.
static func milestone_commit_events_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"milestone_commit_events_batch", params, true)


## Fast C++17 collector of `observer_watched` and `w_observer_state` watchlist/memorial IDs.
static func collect_watched_people(people_tbl: Dictionary, world_view: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"collect_watched_people")) else core.call(&"collect_watched_people", people_tbl, world_view)


## Fast C++17 `_owner_ix` scanner for S11 mundane dead/unowned/decayed item GC.
static func scan_gc_mundane_items(
	owner_ix: Dictionary,
	items_tbl: Dictionary,
	people_tbl: Dictionary,
	living_tbl: Dictionary,
	places_tbl: Dictionary,
	year: int,
	decay_wait: int
) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_gc_mundane_items"):
		return null
	return core.call(
		&"scan_gc_mundane_items", owner_ix, items_tbl, people_tbl, living_tbl, places_tbl, year, decay_wait
	)


## Fast C++17 S11 event pruning exemption + observer-archive filter over candidate events.
static func filter_prune_event_candidates(
	candidates: Array,
	cand_types: PackedStringArray,
	cand_datas: Array,
	people_tbl: Dictionary,
	protected_events: Dictionary,
	protected_entities: Dictionary,
	active_arc_ids: Dictionary,
	active_arc_event_ids: Dictionary,
	obs_watched_ids: Dictionary
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"filter_prune_event_candidates"):
		return {}
	var res: Variant = core.call(
		&"filter_prune_event_candidates",
		candidates,
		cand_types,
		cand_datas,
		people_tbl,
		protected_events,
		protected_entities,
		active_arc_ids,
		active_arc_event_ids,
		obs_watched_ids
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 S11 dead-stranger compaction candidate scanner.
static func scan_dead_compaction_candidates(
	dead_uncompacted: Dictionary,
	people_tbl: Dictionary,
	obs_watched_ids: Dictionary,
	year: int,
	retain_full_years: int
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_dead_compaction_candidates"):
		return {}
	var res: Variant = core.call(
		&"scan_dead_compaction_candidates",
		dead_uncompacted,
		people_tbl,
		obs_watched_ids,
		year,
		retain_full_years
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 Spring procedural-marriage tie + living bucket scanner.
static func scan_procedural_marriage_buckets(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"scan_procedural_marriage_buckets", params, true)


## Fast C++17 2-pointer merge + FNV-1a/PCG32 pulse filter for EventEngine.run_npc_season.
static func filter_npc_event_pulses(
	c_pids: PackedStringArray,
	sampled_ids: PackedStringArray,
	h_pulse_pref: int,
	abs_season: int,
	p_npc0: float
) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"filter_npc_event_pulses"):
		return null
	return core.call(&"filter_npc_event_pulses", c_pids, sampled_ids, h_pulse_pref, abs_season, p_npc0)


## Fast C++17 scatter of deferred `econ_mults` into slot-indexed `out_by_slot` for S2.
static func scatter_econ_mults_to_slots(
	slot_recs: Array,
	econ_recs: Array,
	econ_slots: PackedInt32Array,
	econ_mults: PackedFloat64Array,
	pslot_map: Dictionary,
	out_by_slot: PackedFloat64Array
) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scatter_econ_mults_to_slots"):
		return null
	return core.call(&"scatter_econ_mults_to_slots", slot_recs, econ_recs, econ_slots, econ_mults, pslot_map, out_by_slot)


## Fast C++17 gather of `out_soa_recs` + `_s2_age_dirty` marking for S2.
static func gather_s2_soa_and_mark_age_dirty(
	seg_soa_slot: PackedInt32Array,
	slot_recs: Array,
	s2_age_dirty: PackedByteArray,
	out_soa_recs: Array
) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"gather_s2_soa_and_mark_age_dirty"):
		return null
	return core.call(&"gather_s2_soa_and_mark_age_dirty", seg_soa_slot, slot_recs, s2_age_dirty, out_soa_recs)


## Fast C++17 collector of recent non-filler beat actor PIDs for `NpcMilestones`.
static func collect_recent_beat_pids(events_tbl: Dictionary, event_ids: Array) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"collect_recent_beat_pids")) else core.call(&"collect_recent_beat_pids", events_tbl, event_ids)


## Fast C++17 batch milestone-kind picker + lookup-cache requirement collector.
static func milestone_pick_kinds_batch(
	people_tbl: Dictionary,
	to_launch: PackedStringArray,
	season_abs: int,
	max_forged_npc: int,
	ruin_pilg_mult: float,
	milestone_kinds_cfg: Array = []
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"milestone_pick_kinds_batch"):
		return {}
	var res: Variant = core.call(
		&"milestone_pick_kinds_batch",
		people_tbl,
		to_launch,
		season_abs,
		max_forged_npc,
		ruin_pilg_mult,
		milestone_kinds_cfg
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 packer for `NpcAgencyEngine._run_eval_and_commit_native_cached` inputs.
static func pack_agency_eval_inputs(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"pack_agency_eval_inputs", params, true)


## Fast C++17 top-50 living rated PIDs scan (fallback when `RatingService` instance not passed).
static func collect_top50_rating_pids(ratings_tbl: Dictionary, people_tbl: Dictionary, cutoff: int) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"collect_top50_rating_pids")) else core.call(&"collect_top50_rating_pids", ratings_tbl, people_tbl, cutoff)


## Fast C++17 Spring `realm >= 3` untracked milestone slot scanner.
static func milestone_spring_scan_realm3(s2_rlm: PackedInt32Array, s2_fl: PackedByteArray, slot_ids: PackedStringArray, tracked: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"milestone_spring_scan_realm3")) else core.call(&"milestone_spring_scan_realm3", s2_rlm, s2_fl, slot_ids, tracked)


## Fast C++17 `WorldMoney` pre-step purse & alive-mask gatherer.
static func gather_money_old_purses(
	soa_recs: Array,
	soa_old_purses: PackedFloat64Array,
	alive_mask: PackedByteArray,
	check_dead: bool,
	has_lt_key: bool
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"gather_money_old_purses"):
		return {}
	var res: Variant = core.call(
		&"gather_money_old_purses", soa_recs, soa_old_purses, alive_mask, check_dead, has_lt_key
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 `WorldMoney` batch `linh_thach` write-back onto `soa_recs`.
static func apply_purse_writes_batch(
	soa_recs: Array, final_purses: PackedFloat64Array, changed_indices: PackedInt32Array
) -> bool:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"apply_purse_writes_batch"):
		return false
	core.call(&"apply_purse_writes_batch", soa_recs, final_purses, changed_indices)
	return true


## Fast C++17 S2 post-step array gatherer (`soa_recs`, `soa_loose_recs`, `s6_npc_beasts`, `s4_fam_*`).
static func gather_s2_post_arrays(
	slot_recs: Array,
	soa_slot: PackedInt32Array,
	multi_seg: bool,
	acc_loose_slots: PackedInt32Array,
	acc_beast_slots: PackedInt32Array,
	acc_fam_elig: PackedInt32Array,
	acc_fam_child: PackedInt32Array,
	acc_fam_parent: PackedInt32Array,
	track_families: bool
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"gather_s2_post_arrays"):
		return {}
	var res: Variant = core.call(
		&"gather_s2_post_arrays",
		slot_recs,
		soa_slot,
		multi_seg,
		acc_loose_slots,
		acc_beast_slots,
		acc_fam_elig,
		acc_fam_child,
		acc_fam_parent,
		track_families
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 `EventEngine` NPC candidate-template pacing/tam_ma/base-weight pre-filter.
static func filter_npc_event_candidates(
	cand_meta: Array,
	pid: String,
	abs_season: int,
	npc_tam_ma: float,
	w_unit: float,
	has_pctx: bool,
	p_fw: Dictionary,
	p_fl: Dictionary,
	p_lf: Dictionary
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"filter_npc_event_candidates"):
		return {}
	var res: Variant = core.call(
		&"filter_npc_event_candidates", cand_meta, pid, abs_season, npc_tam_ma, w_unit, has_pctx, p_fw, p_fl, p_lf
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 `MapProduction._season_native` input array packer (price indices, local pops, site arrays).
static func pack_map_production_inputs(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"pack_map_production_inputs", params, true)


## Fast C++17 `MapProduction._season_native` output writeback (sites, regions, territory_production).
static func commit_map_production_writeback(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"commit_map_production_writeback", params, true)


## Fast C++17 SoA `NpcMilestones` lookup-cache collector using persistent `AgencyWorldState`.
static func collect_milestone_lookup_cache_cached(
	db_id: int,
	slot_recs: Array,
	slot_ids: PackedStringArray,
	dirty_slots: PackedInt32Array,
	need_protege_sects: Dictionary,
	need_protege_locs: Dictionary,
	need_elder_sects: Dictionary
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"collect_milestone_lookup_cache_cached"):
		return {}
	var res: Variant = core.call(
		&"collect_milestone_lookup_cache_cached",
		db_id,
		slot_recs,
		slot_ids,
		dirty_slots,
		need_protege_sects,
		need_protege_locs,
		need_elder_sects
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 S7 -> S8.3 `ag_lt200` purse threshold sync into persistent `AgencyWorldState`.
static func sync_agency_purses_from_s7(
	db_id: int, soa_slot: PackedInt32Array, final_purses: PackedFloat64Array, head_upd: Dictionary
) -> void:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"sync_agency_purses_from_s7"):
		return
	core.call(&"sync_agency_purses_from_s7", db_id, soa_slot, final_purses, head_upd)


## Fast C++17 `NpcArcEngine` Phase 1 survival, claim-refresh & colocation pre-filter.
static func arc_phase1_filter_batch(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"arc_phase1_filter_batch", params, true)


## Fast C++17 `MarketAuctions` regional bidder pool gatherer using People Sim SoA (`0.12 ms` vs `10 ms`).
static func gather_auction_region_pools(
	slot_recs: Array,
	s2_flags: PackedByteArray,
	s2_reg_idx: PackedInt32Array,
	wanted_reg_mask: PackedByteArray,
	reg_ids: PackedStringArray
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"gather_auction_region_pools"):
		return {}
	var res: Variant = core.call(
		&"gather_auction_region_pools", slot_recs, s2_flags, s2_reg_idx, wanted_reg_mask, reg_ids
	)
	return res as Dictionary if res is Dictionary else {}


## Fast C++17 `DaoLineages` deterministic eviction candidate picker (128-entry scan in ~0.005 ms).
static func dao_lineage_pick_evict(
	lineages: Dictionary, people_tbl: Dictionary, player_id: String
) -> Variant:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"dao_lineage_pick_evict"):
		return null
	return core.call(&"dao_lineage_pick_evict", lineages, people_tbl, player_id)


## Fast C++17 builder for `WorldDB._living_slots` in exact `_living` insertion order (`0.04 ms` vs `1.8 ms`).
static func build_living_slots(living: Dictionary, pslot: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"build_living_slots")) else core.call(&"build_living_slots", living, pslot)


## Fast C++17 O(1) candidate sampler for `NpcArcEngine._pick_organic_pair_fast` / `_pick_partner_fast`.
static func arc_sample_o1_candidates(params: Dictionary) -> Dictionary:
	return _call_core_dict(&"arc_sample_o1_candidates", params, true)


## Fast C++17 arc stage event logger (`mode=0`) & memory/trait-drift committer (`mode=1`).
static func arc_stage_commit_native(params: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"arc_stage_commit_native")) else core.call(&"arc_stage_commit_native", params)


## Zero-copy in-place [code]WorldSimCore.step_s2_people_batch_inplace[/code] wrapper (Cycle 9 #10).
## [param io_bufs] holds the 6 detached mutable S2 columns (`age`, `flags`, `realm`, `stage`,
## `bt_fate_realm`, `bt_fate_ok`) with refcount 1 so C++ mutates living slots in place without
## copying dead slots. Returns `{}` if unavailable.
static func step_s2_people_batch_inplace(params: Dictionary, io_bufs: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"step_s2_people_batch_inplace"):
		return {}
	var res: Variant = core.call(&"step_s2_people_batch_inplace", params, io_bufs)
	return res as Dictionary if res is Dictionary else {}


## Fast O(living) native realm headcount for S2 thermostats (`[total, r0, r1, r2, r3, r4plus]`).
static func count_s2_living_realms(
	living_slots: PackedInt32Array, flags: PackedByteArray, realm: PackedInt32Array
) -> PackedInt32Array:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"count_s2_living_realms"):
		return PackedInt32Array()
	var res: Variant = core.call(&"count_s2_living_realms", living_slots, flags, realm)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Fast C++17 structural fingerprint pre-filter for [method RatingService.refresh].
## When [param collect_opts] is non-empty, also populates `waiting_hi`, `waiting_lo`, `by_realm`, `by_id`,
## `top`, `kd_fighters`, and `waiting_total` in the same pass.
static func scan_rating_refresh_fast(
	living_recs: Array, ratings_tbl: Dictionary, items_tbl: Dictionary, people_tbl: Dictionary,
	data_version: String, max_realm: int, season_key: int, now_season: int,
	spy: float, natal_sig_step: float, sig_fp_cache: Dictionary, collect_opts: Dictionary = {}
) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"scan_rating_refresh_fast"): return {}
	var res: Variant = core.call(
		&"scan_rating_refresh_fast", living_recs, ratings_tbl, items_tbl, people_tbl,
		data_version, max_realm, season_key, now_season, spy, natal_sig_step, sig_fp_cache, collect_opts
	)
	return res as Dictionary if res is Dictionary else {}

## Fast C++17 living-NPC item clutter scan for Autumn S11 (`null` if unavailable).
static func scan_living_item_clutter(params: Dictionary) -> Variant:
	var core: RefCounted = get_core()
	return null if (core == null or not core.has_method(&"scan_living_item_clutter")) else core.call(&"scan_living_item_clutter", params)

## Fast C++17 event-index sync for Spring S11 (`-1` unavailable, `0` missing id, `1` ok).
static func sync_event_index_inc(params: Dictionary) -> int:
	var core: RefCounted = get_core()
	return -1 if (core == null or not core.has_method(&"sync_event_index_inc")) else int(core.call(&"sync_event_index_inc", params))

## Fast C++17 aged-event candidate collector for Spring S11 (`{}` if unavailable).
static func collect_aged_event_candidates(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"collect_aged_event_candidates"): return {}
	var res: Variant = core.call(&"collect_aged_event_candidates", params)
	return res as Dictionary if res is Dictionary else {}
